# Build guide

This guide covers local builds and CI. An overview of the pipeline is in
[ARCHITECTURE.md](ARCHITECTURE.md).

## Prerequisites

| Requirement | Needed for | Notes |
| --- | --- | --- |
| Debian trixie host or container | ISO | CI builds the ISO in `debian:trixie`; the kernel is built on `ubuntu-latest` |
| Docker | ISO and helpers | Host user must be in the `docker` group; the ISO container runs with `--privileged`. `scripts/build-helpers.sh` uses a plain `debian:trixie` container |
| `rustc` and `cargo` >= 1.75 | helpers (host mode) | Only needed for `scripts/build-helpers.sh --native` and `sudo make iso`; the default `docker-build.sh` installs trixie's 1.85 toolchain in its container |
| Kernel build deps | kernel | `build-essential bc bison flex libelf-dev libssl-dev dpkg-dev fakeroot rsync kmod cpio zstd xz-utils python3 debhelper` |
| QEMU | smoke test | `qemu-system-x86` for BIOS; add `ovmf` for the UEFI boot test |
| GitHub CLI (`gh`) | CI | authenticated with `gh auth login` |

Install the kernel dependencies on a Debian/Ubuntu host with:

```bash
sudo apt-get update
sudo apt-get install -y --no-install-recommends \
    build-essential bc bison flex libelf-dev libssl-dev dpkg-dev \
    fakeroot rsync kmod cpio zstd xz-utils python3 debhelper
```

No build step requires root on the host: the kernel script builds as a normal
user, and the ISO script isolates root work inside the container. Running the
ISO build directly on a trixie host with `make iso` does require root because
`debootstrap` needs it.

## Kernel version resolution

`scripts/build-kernel.sh` tracks the `6.12.y` series by default:

- `KERNEL_SERIES` (default `6.12`) selects the upstream directory
  `https://cdn.kernel.org/pub/linux/kernel/v6.x/`.
- If `KERNEL_VERSION` is empty, the script lists that directory, picks the
  highest `linux-6.12.<n>.tar.xz` with `sort -V`, and downloads it with retries.
  The tarball SHA-256 is recorded in `$OUT/<tarball>.sha256`.
- If `KERNEL_VERSION` is set (for example `6.12.48`), that exact release is
  used and no listing/resolution step is needed.

The GitHub Actions workflow pins `KERNEL_VERSION=6.12.121` for reproducible
release images. Override it with the workflow's `kernel_version` input when
you want a newer 6.12.y.

The base configuration comes from the newest `linux-config-6.12_*_amd64.deb`
in the Debian pool when available; the generic `config.amd64_none_amd64` file
is preferred, and the cloud, real-time and debug variants are skipped (the
cloud config has no USB or input stack). Otherwise the script falls back to
`x86_64 defconfig`, which reduces hardware coverage. On top of that,
`config/kernel/fragment.config` is applied line by line with `scripts/config`,
followed by `make olddefconfig` and safety checks (module signature
enforcement off, no trusted keys, debug info off, `WERROR` off). The final
config is saved as `out/kernel/config-<VERSION>-eagle` and a manifest as
`out/kernel/kernel-build-info.txt`.

The script also forces `-march=x86-64 -mtune=generic` for the main kernel,
the compressed boot stub and the UEFI EFI stub. Without this, a host
GCC defaulting to x86-64-v3 (as Ubuntu 25.10's GCC 15 does) can put
BMI1/BMI2 in the decompressor or EFI stub, which faults on baseline
x86-64 laptops before the kernel banner appears.
The baseline ISA is enforced: the script patches both early-boot
Makefiles (the x86 EFI-stub Makefile discards
`KBUILD_CFLAGS`, so it needs its own `cflags-y` line), exports the flags for
the main build, and fails if either patch did not take. After the packages
are built it disassembles the compiled decompressor and EFI-stub objects and
fails if any BMI/ADX instruction is present; runtime-dispatched main-kernel
functions such as zstd's `*_bmi2` are not part of that check.

After `olddefconfig` the script applies extra checks and runs
`olddefconfig` again: module signature enforcement is disabled (the lockdown
LSM selects `MODULE_SIG`, so signature support itself stays built in),
trusted/revocation keys are cleared, and `DEBUG_INFO_NONE` is selected
(in 6.12 `DEBUG_INFO` is a hidden choice symbol, so disabling it
alone is not enough) with every DWARF/BTF option cleared. The script then fails the
build if `CONFIG_DEBUG_INFO=y` is still set. A second safety net verifies
that the USB and input drivers a desktop cannot boot without are built
in - `USB_SUPPORT`, the xHCI/EHCI/OHCI/UHCI host controllers,
`USB_STORAGE`, `USB_HID`, `HID`, `HID_GENERIC`, `INPUT_EVDEV`,
`INPUT_MOUSE`, the PS/2 mouse/touchpad drivers, and I2C HID - and fails
the build if any `CONFIG_*=y` symbol is missing from the final config.
(`USB_SUPPORT` is a hidden gate symbol: without it, `olddefconfig`
silently drops every `CONFIG_USB_*` line.) A third check covers the UEFI
handoff and live-image plumbing - `EFI`, `EFI_STUB`, `EFIVAR_FS`,
`FB_EFI`, `FRAMEBUFFER_CONSOLE`, `VT`, `SQUASHFS`, `SQUASHFS_XZ`,
`SQUASHFS_ZSTD`, `OVERLAY_FS`, `BLK_DEV_LOOP` and `ISO9660_FS`, plus the
common built-in storage drivers (`SATA_AHCI`, `ATA_PIIX`, `ATA_GENERIC`,
`BLK_DEV_SD`, `BLK_DEV_SR`, `CDROM`, `NVME_CORE`, `BLK_DEV_NVME`) - so a
config that cannot boot under OVMF or mount its squashfs root fails at
kernel-build time instead of at the UEFI smoke test. A fourth check verifies
the performance and size tuning survived `olddefconfig`: `PREEMPT`,
`PREEMPT_DYNAMIC`, `TRANSPARENT_HUGEPAGE_MADVISE`, `KALLSYMS`,
`MODULE_COMPRESS_ZSTD` and `NR_CPUS=64`, with `PREEMPT_VOLUNTARY`,
`PREEMPT_NONE`, `TRANSPARENT_HUGEPAGE_ALWAYS`, `KALLSYMS_ALL`,
`SLUB_DEBUG`, `MAXSMP`, `INIT_ON_ALLOC_DEFAULT_ON` and the xz/gzip module
compressors disabled.

The script also patches `scripts/package/mkdebian` so the image package
declares `Provides: wireguard-modules (= 1.0.0)` (the kernel has
`CONFIG_WIREGUARD=m` built in) and its `kmod`/`initramfs-tools` runtime
dependencies. Without that virtual package, apt satisfies the `wireguard`
metapackage's dependency with a stock Debian kernel and installs
`linux-image-rt-amd64` next to the Eagle kernel. The package is inspected
with `dpkg-deb -f` after the build and the script fails if the `Provides`
or `Depends` fields are missing.

## Build the kernel locally

```bash
./scripts/build-kernel.sh
```

The script produces Debian packages in `out/kernel/` using `make bindeb-pkg`.
Only the image package is later staged into the ISO; the debug, headers and
`linux-libc-dev` packages stay in `out/kernel/`.

Environment variables:

| Variable | Default | Meaning |
| --- | --- | --- |
| `KERNEL_SERIES` | `6.12` | Upstream series to track |
| `KERNEL_VERSION` | empty | Exact version such as `6.12.48`; empty means latest of the series |
| `JOBS` | `nproc` | Parallel `make` jobs |
| `OUT` | `<repo>/out/kernel` | Directory for `.deb` packages, config and manifest |
| `WORK` | `<repo>/work-kernel` | Scratch directory for the tarball and source tree |
| `KDEB_PKGVERSION` | `<VERSION_ID>-1` from branding (currently `1.0.2-1`) | Debian package version passed to `bindeb-pkg` |

Pin a version and control parallelism like this:

```bash
KERNEL_VERSION=6.12.48 JOBS=8 ./scripts/build-kernel.sh
```

The `Makefile` wrapper sets the series for you:

```bash
make kernel
```

## Build the helper binaries

`config/includes.chroot/usr/local/bin/` keeps readable Bash/Python fallback
scripts, but the image ships four compiled Rust helpers built from
`tools/eagle-tools/` (zero external crates, std only, no `unsafe`, edition
2021, MSRV 1.75):

| Binary | Purpose |
| --- | --- |
| `eagle-info` | system summary (`info` alias, `--boot-greeting`) |
| `eagle-wallpaper-init` | seed the Xfce wallpaper keys once (`EAGLE_WALLPAPER` override) |
| `eagle-xfdesktop` | seed wallpaper in-process, then exec `xfdesktop` |
| `eagle-trust-launchers` | mark live-session desktop launchers trusted via `gio set` |

Build and test them in a clean `debian:trixie` container (rustc/cargo 1.85,
matching the image glibc):

```bash
bash scripts/build-helpers.sh
```

The script installs trixie's `rustc` and `cargo` in the container, runs
`cargo test --offline --locked` (32 unit and 10 integration tests), builds the
release binaries into a temporary target directory, installs them in
`out/helpers/` and runs `scripts/test-wallpaper-init.sh` against the Rust
`eagle-wallpaper-init`. On a Debian trixie host with `rustc`/`cargo` installed
you can build natively instead:

```bash
bash scripts/build-helpers.sh --native
```

Compiled helper binaries are build artifacts: they live under `out/` (ignored
by git) and must never be committed to `config/`. `config/live-build/build.sh`
verifies every `out/helpers/` file is an x86-64 ELF executable, stages them
over the script fallbacks, and extracts them from the finished squashfs to
compare byte-for-byte. `eagle-trust-launchers` calls `/usr/bin/gio`, so the
base package list includes `libglib2.0-bin`; the build gate fails if
`/usr/bin/gio` is missing. `make helpers` runs the default container build.

## Build the ISO locally

With kernel packages in `out/kernel/`:

```bash
./scripts/docker-build.sh
```

The script checks for a usable `out/kernel/linux-image-*.deb` (ignoring
`*-dbg` packages), runs `scripts/build-helpers.sh` to produce `out/helpers/`,
then starts a privileged `debian:trixie` container with the repository
mounted at `/build`, installs the live-build toolchain and `file`, runs
`config/live-build/build.sh`, and fixes file ownership back on the host.
`build.sh` stages the Rust helpers over the fallback scripts, copies all
`packages*.list.chroot` files, stages the branding and the custom kernel image
package, then runs `lb config` and `lb build`. The kernel package version must
start with the branded `VERSION_ID` (currently `1.0.2-`), so a stale kernel
`.deb` cannot be mixed into a new image. This produces:

```
out/eagle-os-1.0.2-amd64.hybrid.iso
out/eagle-os-1.0.2-amd64.hybrid.iso.sha256
```

The version string comes from `VERSION_ID` in `config/branding/os-release`
(falling back to `1.0.2`), so the output name follows
`eagle-os-<VERSION>-amd64.hybrid.iso`. Squashfs compression defaults to
`zstd` at level 19, which decompresses faster at boot and install time while
still keeping the ISO small for weak connections; set `COMPRESSION=xz` (and
optionally `SQUASHFS_LEVEL=<n>`) to override the compressor or level. To build directly on a Debian trixie host instead of
using Docker, install the live-build toolchain and `rustc`/`cargo`, then run
`sudo make iso` (it runs `scripts/build-helpers.sh --native` before
`build.sh`).

After `lb build`, `build.sh` inspects the squashfs and fails the build if
the branding version/codename is wrong, if any kernel package other than the
Eagle kernel is installed, if `/boot` or `/usr/lib/modules` contains another
kernel, if the kernel package lacks `Provides: wireguard-modules`, if any
unexpected service/timer/socket is enabled (mail, proxy, flow, DNS, integrity
and optional security daemons), if a stale unit alias or pruned XDG autostart
entry is still present, if required networking/Bluetooth/CUPS/firewall/auditd/
AppArmor units or Xfce/Eagle autostart entries are missing, if any helper is
not the staged x86-64 ELF binary, if `/usr/bin/gio` is missing, if
hardening-runtime's GRUB drop-in leaked into the image, or if the live
`MODULES=list` initramfs config or the performance sysctl overrides are
missing.

## Full local sequence

```bash
git clone https://github.com/CyberRageAnonymous/eagle-os.git
cd eagle-os

bash scripts/lint.sh             # fast, no-build checks
./scripts/build-kernel.sh        # kernel debs in out/kernel/
./scripts/docker-build.sh        # ISO in out/
bash scripts/smoke-test.sh       # boots the ISO in QEMU (BIOS)
bash scripts/uefi-smoke-test.sh  # boots the ISO through OVMF (UEFI)
```

`make help` prints `lint`, `helpers`, `kernel`, `docker-iso`, `iso`, `smoke`
and `clean` (`distclean` is a valid target but is not listed). `make clean`
removes `out`, `work` and `work-kernel`.

The smoke test boots the ISO with `qemu-system-x86_64 -m 2048 -smp 2` and a
file-backed serial console, then waits up to `BOOT_TIMEOUT` seconds (default
600) for `EAGLE-INSTALLER-READY`, the marker the installer prints to the serial
port when it starts. It stops QEMU and passes as soon as the marker appears; a
kernel panic fails immediately. Logs go to `out/smoke-test.log`.

`uefi-smoke-test.sh` boots the same image through OVMF and waits for the same
`EAGLE-INSTALLER-READY` marker on the serial console (default 600 s), failing
on an OVMF exception or kernel panic. It needs the `ovmf` package and is the
check that catches UEFI boot and handoff regressions.

## GitHub Actions dispatch

Trigger a build from a checkout of the repository:

```bash
gh workflow run build.yml -f target=all
gh workflow run build.yml -f target=kernel
gh workflow run build.yml -f target=iso -f kernel_version=6.12.48
```

The `target` input accepts `all` (the default), `kernel` and `iso`:

- `all` builds the kernel and then the ISO.
- `kernel` builds and uploads only the kernel packages; the ISO job is skipped.
- `iso` still builds the kernel first: the kernel job has no target filter and
  the ISO job depends on it.

An empty `kernel_version` builds the pinned `6.12.121`; pass an explicit
version (for example `6.12.130`) to build a different 6.12.y release.

Watch and download:

```bash
gh run watch                       # follow the most recent run
gh run list --workflow build.yml   # find a run id
gh run download <run-id> -n iso    # ISO and .sha256
gh run download <run-id> -n kernel-debs
```

Artifacts are named `iso` and `kernel-debs` and are retained for 30 days. The
ISO artifact is uploaded with `if: always()`, so it is available even when the
smoke test fails.

Cache behavior: the `kernel` job restores `out/kernel` from `actions/cache@v4`.
The key is `kernel-6.12-<version>-<hash of fragment.config and build-kernel.sh>`.
An exact hit skips the kernel compile; changing the fragment, the build script,
the series or the pinned version produces a fresh build.

## Download artifacts

Every successful build publishes the ISO and its checksum as the `iso`
artifact on the workflow run (30-day retention). There is no GitHub Release
step: the hybrid ISO is larger than GitHub's 2 GiB release-asset limit.

Download from the Actions page or with the GitHub CLI:

```bash
gh run list -R CyberRageAnonymous/eagle-os --workflow build.yml --limit 5
gh run download <run-id> -R CyberRageAnonymous/eagle-os -n iso
```

To build on demand, run the workflow manually (`workflow_dispatch`) with
`target=all` or `target=iso`. Pushing a `v*` tag still triggers a build, but
it does not create a release.

To publish one approved run on the website, dispatch **Publish approved
build** (`publish.yml`) with that `run_id` and approve the `release`
environment deployment. The workflow verifies the run on `main`, reads the
exact ISO size and checksum from the `iso` artifact with small range
requests, runs the website checks, and commits `data/latest.json` to the
`website` branch. Optional `download_url` points the site button at external
storage when available. Test builds stay out of the site until approved.

## How to bump the kernel series

1. Change `KERNEL_SERIES` in `.github/workflows/build.yml` (and the `kernel`
   target in `Makefile` if you want local parity).
2. Check that `config/kernel/fragment.config` still uses valid symbols for the
   new series; `olddefconfig` drops unknown ones automatically.
3. Optionally pin `KERNEL_VERSION` when dispatching the workflow to test a
   single release first.
4. Run `bash scripts/lint.sh` and a `target=kernel` build, then a full build.

To bump only the point release within 6.12, pin `KERNEL_VERSION`; the cache key
will change and a new kernel will be built.

## How to add packages

Edit `config/live-build/packages.list.chroot`: one exact lowercase package name
per line, no versions, comments start with `#`. The lint script rejects spaces
and uppercase letters on non-comment lines. Packages from `non-free` and
`non-free-firmware` are allowed by the `lb config` archive areas. Rebuild the
ISO afterwards; the kernel does not need to be rebuilt.

The build script copies every `packages*.list.chroot` file, so a separate list
(for example `packages-security.list.chroot`) can be added without editing
`build.sh`. Installer dependencies (`whiptail`, `sgdisk` via `gdisk`, `rsync`,
`grub*`, `parted`, `dosfstools`, `e2fsprogs`) are already present and should be
kept. Third-party archives live in `config/archives/`; the current Kali source
is pinned in `kali.pref.chroot` and is used only for `metasploit-framework`,
its `libaio1t64` dependency, and PowerShell 7.

## How to change branding

Edit files under `config/branding/`:

- Identity: `os-release`, `lsb-release`, `issue`, `issue.net`, `motd`.
  Keep `NAME="Eagle OS"` and `ID=eagle` because the lint and
  squashfs verification steps check them.
- Artwork: the metallic lockup lives in `logo/`. Wallpapers are supplied
  as final PNGs only - there is no vector source and no rendering step
  for them in the repository. The six source images in
  `wallpapers/source/` (`cobalt-halo.png`, `cobalt-waves.png`,
  `crimson-forge.png`, `crimson-peaks.png`, `crimson-sentinel.png`, and
  `crimson-tide.png`) are shipped under `/usr/share/backgrounds/eagle/`
  with their own names. `config/live-build/build.sh` centre-crops
  `wallpapers/source/cobalt-halo.png` to 1920x1080
  (`-resize '1920x1080^' -gravity center -extent 1920x1080`) to create
  the default wallpaper, `/usr/share/backgrounds/eagle/eagle-wallpaper.png`;
  the same file is staged as an optional GRUB theme `background.png` (not
  enabled by default). To
  change the default, point the `DEFAULT_SRC` candidate list in
  `build.sh` at a different supplied PNG, or replace
  `wallpapers/source/cobalt-halo.png`.
- Boot themes: `plymouth/eagle/` (uses the crest image, enabled on the
  installed system) and `grub/theme.txt` (optional, not enabled by default;
  Eagle OS uses the text console for reliability).
- Desktop: `xfce4/xfce4-desktop.xml`; greeter and XFCE settings are applied by
  `config/hooks/normal/0200-desktop.hook.chroot`.
- Text: `ascii-logo.txt`, shown by `eagle-info`.

Keep all identity text as "Eagle OS" with the tagline "Built to fly.".
`scripts/lint.sh` rejects legacy product names, the old numbered identity and
the old two-version tagline anywhere in the repository, including the
HTML-encoded ampersand form inside SVG comments and titles. In an SVG (for
example the boot splash under `config/branding/syslinux/`), update the
rendered text nodes too; lint cannot check what the splash renders.

### Boot menus

BIOS and UEFI boot the same plain text GRUB menu (`grub-pc` and `grub-efi`),
so the install-only menu and the installed-system detection behave
identically on both firmware types. On a fresh boot the menu is visible
for 10 seconds and **Install Eagle OS** is the default; when an
installation is found, **Boot installed Eagle OS** is the default with
`timeout=2` and a hidden menu, so the installed system starts
automatically after the 2-second delay. Holding Esc during that delay
shows the text menu. There are no live-session, safe-graphics or extra
utility entries:

| Entry | Behaviour |
| --- | --- |
| **Install Eagle OS** | Default on a fresh boot with a visible 10-second menu; boots with `eagle.installer=1` and starts the text installer on tty1 |
| **Boot installed Eagle OS** | Entry with `--id=eagle-installed`; searches for `/etc/eagle-os/installed`, sets `prefix` to the installed `/boot/grub`, and loads its `grub.cfg`. Becomes the default with `timeout=2` and `timeout_style=hidden` when the marker is found. |

The splash SVG `config/branding/syslinux/splash.svg` is still staged by
`config/live-build/build.sh` into `config/bootloaders/splash.svg` for
live-build, but the text-only menu does not load a splash or theme. The
shared GRUB platform setup is `config/bootloaders/grub-pc/config.cfg`,
which is text-only (`terminal_output console`) with no graphical terminal,
font loading, video driver probing or PC-speaker beep.
`config/hooks/normal/0800-menu.hook.binary` rewrites the generated GRUB
menu with the two entries above and branch-specific timeouts: a
marker search for `/etc/eagle-os/installed` sets `default=eagle-installed`,
`timeout=2` and `timeout_style=hidden` when found, otherwise `default=0`,
`timeout=10` and `timeout_style=menu`. The hook loads `part_gpt`,
`part_msdos`, `ext2` and `btrfs` before the marker search so the search can
read installed roots, and loads the `search` module from the ISO on BIOS
(it is built into the EFI core image); it never sets `root=`. A copy of
`boot/grub/unicode.pf2` is still staged next to `config.cfg` but is not
loaded. The build fails if the packaged `ext2`, `btrfs` or `search` GRUB
modules are not staged for the relevant platform, if the platform setup is
not text-only, or if either the BIOS `grub_eltorito` or the UEFI `efi.img`
El Torito boot image is missing.

The installed system's GRUB defaults come from `0100-branding.hook.chroot`:
`GRUB_DEFAULT=0`, `GRUB_TIMEOUT=2`, `GRUB_TIMEOUT_STYLE=hidden`,
`GRUB_RECORDFAIL_TIMEOUT=2`, `GRUB_DISABLE_OS_PROBER=true`,
`GRUB_DISABLE_RECOVERY=true`, `GRUB_TERMINAL=console`, no `GRUB_THEME`, and
`quiet splash` so the branded Plymouth splash still shows. The hook also
removes the execute bit on `/etc/grub.d/30_uefi-firmware` (`chmod -x`), so
the installed fallback text menu contains only Eagle OS (and its Advanced
options) with no firmware-setup shortcut. The installed system therefore
boots automatically with no visible menu; hold Esc (or Shift) during the
first 2 seconds to show the plain text GRUB menu. With recovery entries
disabled, boot into a rescue shell by pressing `e` on the Eagle OS entry and
appending `systemd.unit=rescue.target` (or `single`) to the `linux` line.

If you rename a boot entry, update the hook, and update
[USAGE.md](USAGE.md) and [TROUBLESHOOTING.md](TROUBLESHOOTING.md) to match.
`config/live-build/build.sh` asserts that the install-only menu is present
(`Install Eagle OS`, `eagle.installer=1`, the installed-system entry,
`configfile ($eagle_inst_dev)/boot/grub/grub.cfg`, `set default=eagle-installed`,
`set timeout=10`, `set timeout=2`, `set timeout_style=hidden`,
`terminal_output console`, no `Try Eagle OS` and no submenu) and fails if
`/etc/eagle-os/installed` leaks into the squashfs image: the ISO would
then find its own marker. It also checks the installed `/etc/default/grub`
has the hidden text auto-boot settings. `scripts/test-boot-menu.sh` covers
the hook, branch-specific timeouts, text-only platform setup, harmless
font staging and BIOS module loading.

Then rebuild the ISO. Branding sources are optional in the hooks, so a
missing file does not fail the build.

## Troubleshooting build failures

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `debhelper` or `dpkg-deb` errors during `bindeb-pkg` | Missing kernel build dependencies | Install the full dependency list above, especially `debhelper`, `dpkg-dev` and `fakeroot` |
| Kernel config mismatch, many new/unset options after `olddefconfig` | Fragment symbol removed or renamed upstream | Check `scripts/config` warnings, update `config/kernel/fragment.config`, delete `$WORK/config-base` to re-extract the Debian config |
| ISO build fails with permission or mount errors | Docker not privileged or user not in `docker` group | Use the provided `scripts/docker-build.sh` (it passes `--privileged`) and add your user to the `docker` group |
| `No kernel packages found` from the ISO script | Kernel built to a custom `OUT`, or not built at all | Run `./scripts/build-kernel.sh` first, or pass `KERNEL_DEBS` pointing at the directory with `linux-image-*.deb` |
| `helper directory not found` or `missing executable helper binary` from `build.sh` | `out/helpers/` was not built or is stale | Run `bash scripts/build-helpers.sh` (or use `scripts/docker-build.sh`, which runs it automatically), or pass `HELPERS_DIR` pointing at the four x86-64 ELF helpers |
| `helper ... is not an x86-64 ELF binary` / `image helper differs from the staged Rust binary` | A script fallback was staged instead of compiled binaries, or the squashfs contains different helpers | Rebuild with `scripts/build-helpers.sh` inside `debian:trixie`; do not copy binaries over `config/includes.chroot/usr/local/bin/` |
| `gio (/usr/bin/gio from libglib2.0-bin) is missing` | `libglib2.0-bin` was dropped from the package lists | Keep `libglib2.0-bin` in `config/live-build/packages.list.chroot`; `eagle-trust-launchers` needs `gio set` |
| `no linux-image-*.deb` / `unexpected kernel release` from `build.sh` | Kernel package name lacks the `-eagle` suffix, or only `*-dbg` was staged | Rebuild with the repository fragment so `LOCALVERSION="-eagle"` is set; point `KERNEL_DEBS` at the directory with the matching image package |
| Boot splash fails to render (`no SVG renderer`) | `rsvg-convert` is missing from the build container, so live-build cannot render `config/branding/syslinux/splash.svg` | Install `librsvg2-bin` in the container image (`scripts/docker-build.sh` already does); live-build renders the splash with `rsvg-convert` only, while the default wallpaper crop needs ImageMagick `convert` |
| Build stops with "No space left on device" | Kernel source, chroot and squashfs need several GB | Run `make clean`, free space (CI removes large preinstalled toolchains), and set `WORK`/`OUT` to a larger disk |
| Lint reports non-ASCII bytes | A non-English or smart-quote character slipped into a source file | Replace it with plain ASCII; documentation must be English and ASCII only |
| Lint reports legacy product identity strings | Old branding text remains in a doc or SVG (comments, titles, `<desc>`, visible text nodes or taglines) | Replace with "Eagle OS" / "Built to fly."; the grep also matches HTML-encoded ampersand text, and any numerals rendered into the boot splash SVG must be redesigned so the image itself is correct |
| Smoke test fails with a kernel panic | Broken kernel/config | Inspect `out/smoke-test.log`, fix the fragment and rebuild the kernel |
| Smoke test never sees `EAGLE-INSTALLER-READY` | Boot hangs before the installer starts, or the serial console is silent | Check `out/smoke-test.log` tail, confirm the kernel, initrd and `eagle-installer.service` are in the ISO, raise `BOOT_TIMEOUT` and retry |

Build logs in CI are in the Actions run page; locally the kernel script logs to
stdout, the ISO script logs to stdout, and the QEMU boot log is
`out/smoke-test.log`. The installer writes its own log at runtime, not at build
time; see [TROUBLESHOOTING.md](TROUBLESHOOTING.md).
