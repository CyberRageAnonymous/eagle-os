# Build guide

This guide covers local builds and CI. An overview of the pipeline is in
[ARCHITECTURE.md](ARCHITECTURE.md).

## Prerequisites

| Requirement | Needed for | Notes |
| --- | --- | --- |
| Debian trixie host or container | ISO | CI builds the ISO in `debian:trixie`; the kernel is built on `ubuntu-latest` |
| Docker | ISO | Host user must be in the `docker` group; the container runs with `--privileged` |
| Kernel build deps | kernel | `build-essential bc bison flex libelf-dev libssl-dev dpkg-dev fakeroot rsync kmod cpio zstd xz-utils python3 debhelper` |
| QEMU | smoke test | package `qemu-system-x86` |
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

The base configuration comes from the newest `linux-config-6.12_*_amd64.deb`
in the Debian pool when available; the standard amd64 config is preferred and
the `_rt_` real-time variant is skipped. Otherwise the script falls back to
`x86_64 defconfig`, which reduces hardware coverage. On top of that,
`config/kernel/fragment.config` is applied line by line with `scripts/config`,
followed by `make olddefconfig` and a hard safety net (module signing disabled,
no trusted keys, debug info off, `WERROR` off). The final config is saved as
`out/kernel/config-<VERSION>-eagle` and a manifest as
`out/kernel/kernel-build-info.txt`.

The script also forces `-march=x86-64 -mtune=generic` for both the main kernel
and the compressed boot stub. This keeps the image bootable on baseline
x86-64 CPUs even when the build host's GCC defaults to x86-64-v3 (as Ubuntu
25.10's GCC 15 does); without it the decompressor can use BMI1/BMI2 and
triple-fault on older laptops.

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
| `KDEB_PKGVERSION` | `1.0-1` | Debian package version passed to `bindeb-pkg` |

Pin a version and control parallelism like this:

```bash
KERNEL_VERSION=6.12.48 JOBS=8 ./scripts/build-kernel.sh
```

The `Makefile` wrapper sets the series for you:

```bash
make kernel
```

## Build the ISO locally

With kernel packages in `out/kernel/`:

```bash
./scripts/docker-build.sh
```

The script checks for `out/kernel/linux-image-*.deb`, starts a privileged
`debian:trixie` container with the repository mounted at `/build`, installs the
live-build toolchain, runs `config/live-build/build.sh`, and fixes file
ownership back on the host. `build.sh` copies all `packages*.list.chroot` files,
stages the branding and the custom kernel image package, then runs
`lb config` and `lb build`. The result is:

```
out/eagle-os-1.0-amd64.hybrid.iso
out/eagle-os-1.0-amd64.hybrid.iso.sha256
```

The version string comes from `VERSION_ID` in `config/branding/os-release`
(falling back to `1.0`), so the output name follows
`eagle-os-<VERSION>-amd64.hybrid.iso`. To build directly on a Debian trixie host
instead of using Docker, install the live-build toolchain and run
`sudo make iso`.

## Full local sequence

```bash
git clone https://github.com/CyberRageAnonymous/eagle-os.git
cd eagle-os

bash scripts/lint.sh             # fast, no-build checks
./scripts/build-kernel.sh        # kernel debs in out/kernel/
./scripts/docker-build.sh        # ISO in out/
bash scripts/smoke-test.sh       # boots the ISO in QEMU
```

`make help` prints all available targets: `lint`, `kernel`, `docker-iso`,
`iso`, `smoke`, `clean` and `distclean`. `make clean` removes `out`, `work` and
`work-kernel`.

The smoke test boots the ISO with `qemu-system-x86_64 -m 2048 -smp 2 -nographic`
and waits up to `BOOT_TIMEOUT` seconds (default 420) for the `eagle-os login:`
prompt. A kernel panic fails immediately; a timeout on success is expected
because QEMU is left running. Logs go to `out/smoke-test.log`.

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

An empty `kernel_version` resolves the latest release of the 6.12 series.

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

## Release tagging and split parts

Release builds are triggered by pushing a tag matching `v*`:

```bash
git tag v1.0
git push origin v1.0
```

The workflow then publishes a GitHub release titled `Eagle OS 1.0` (the `v`
prefix is stripped). The ISO is split into 1900 MB numbered parts
(`<name>.part-00`, `.part-01`, ...) and a `.sha256` file for the full ISO is
added. Release notes come from `docs/RELEASE_NOTES.md`. Update that file and
the version fields in `config/branding/os-release` before tagging so the image
identity and the release match. The split parts and checksum are attached to
the release; join them before verifying and writing the image.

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
is pinned in `kali.pref.chroot` and is used only for `metasploit-framework`.

## How to change branding

Edit files under `config/branding/`:

- Identity: `os-release`, `lsb-release`, `issue`, `issue.net`, `motd`.
  Keep `NAME="Eagle OS"` and `ID=eagle` because the lint and
  squashfs verification steps check them.
- Artwork: the metallic lockup lives in `logo/`; the vector wallpapers
  (`wallpapers/cobalt-circuit.svg`, `crimson-horizon.svg`, `silver-ring.svg`)
  render to PNG sizes through `wallpapers/render.sh`. Wallpapers supplied as
  final PNGs live in `wallpapers/` and `wallpapers/source/`; every PNG is
  shipped under `/usr/share/backgrounds/eagle/`. `build.sh` centre-crops
  `wallpapers/source/cobalt-halo.png` to `eagle-wallpaper.png`, which is also
  the GRUB background.
- Boot themes: `plymouth/eagle/` (uses the crest image) and `grub/theme.txt`.
- Desktop: `xfce4/xfce4-desktop.xml`; greeter and XFCE settings are applied by
  `config/hooks/normal/0200-desktop.hook.chroot`.
- Text: `ascii-logo.txt`, shown by `eagle-info`.

Keep all identity text as "Eagle OS" with the tagline "Built to fly.".
`scripts/lint.sh` rejects legacy product names, the old numbered identity and
the old two-version tagline anywhere in the repository, including the
HTML-encoded ampersand form inside SVG comments and titles. In an SVG, update
the rendered text nodes too: passing lint does not guarantee the rendered
wallpaper or boot splash no longer shows the old numerals.

Then rebuild the ISO. The hooks treat every branding source as optional, so a
missing file degrades gracefully instead of failing the build.

## Troubleshooting build failures

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `debhelper` or `dpkg-deb` errors during `bindeb-pkg` | Missing kernel build dependencies | Install the full dependency list above, especially `debhelper`, `dpkg-dev` and `fakeroot` |
| Kernel config mismatch, many new/unset options after `olddefconfig` | Fragment symbol removed or renamed upstream | Check `scripts/config` warnings, update `config/kernel/fragment.config`, delete `$WORK/config-base` to re-extract the Debian config |
| ISO build fails with permission or mount errors | Docker not privileged or user not in `docker` group | Use the provided `scripts/docker-build.sh` (it passes `--privileged`) and add your user to the `docker` group |
| `No kernel packages found` from the ISO script | Kernel built to a custom `OUT`, or not built at all | Run `./scripts/build-kernel.sh` first, or pass `KERNEL_DEBS` pointing at the directory with `linux-image-*.deb` |
| `no linux-image-*.deb` / `unexpected kernel release` from `build.sh` | Kernel package name lacks the `-eagle` suffix, or only `*-dbg` was staged | Rebuild with the repository fragment so `LOCALVERSION="-eagle"` is set; point `KERNEL_DEBS` at the directory with the matching image package |
| `no SVG renderer` | Neither `rsvg-convert` nor `convert` is installed | Install `librsvg2-bin` or `imagemagick` inside the container image |
| Build stops with "No space left on device" | Kernel source, chroot and squashfs need several GB | Run `make clean`, free space (CI removes large preinstalled toolchains), and set `WORK`/`OUT` to a larger disk |
| Lint reports non-ASCII bytes | A non-English or smart-quote character slipped into a source file | Replace it with plain ASCII; documentation must be English and ASCII only |
| Lint reports legacy product identity strings | Old branding text remains in a doc or SVG (comments, titles, `<desc>`, visible text nodes or taglines) | Replace with "Eagle OS" / "Built to fly."; the grep also matches HTML-encoded ampersand text, and rendered SVG numerals must be redesigned so the image itself is correct |
| Smoke test fails with a kernel panic | Broken kernel/config | Inspect `out/smoke-test.log`, fix the fragment and rebuild the kernel |
| Smoke test never sees `eagle-os login:` | Boot hangs before login or serial console is silent | Check `out/smoke-test.log` tail, confirm the kernel and initrd are in the ISO, raise `BOOT_TIMEOUT` and retry |

Build logs in CI are in the Actions run page; locally the kernel script logs to
stdout, the ISO script logs to stdout, and the QEMU boot log is
`out/smoke-test.log`. The installer writes its own log at runtime, not at build
time; see [TROUBLESHOOTING.md](TROUBLESHOOTING.md).
