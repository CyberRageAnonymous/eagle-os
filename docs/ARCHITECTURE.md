# Architecture

This document explains how Eagle OS is assembled from the files in this
repository. For commands, see [BUILD.md](BUILD.md); for end-user steps, see
[USAGE.md](USAGE.md).

## System layers

The image is a standard live-build system (it still boots through live-boot)
with a custom kernel and a branding layer on top. It is install-only: the
medium always starts the text installer and never opens a live desktop.

```
+---------------------------------------------------------------+
|  XFCE 4 desktop (LightDM greeter, Arc Dark / Papirus, PipeWire) |
+---------------------------------------------------------------+
|  Debian trixie userland (minbase + XFCE + tools + firmware)    |
+---------------------------------------------------------------+
|  live-boot / live-config + initramfs (squashfs, overlayfs)     |
+---------------------------------------------------------------+
|  Custom Linux 6.12.y kernel (Debian config + eagle fragment)   |
+---------------------------------------------------------------+
|  Firmware: GRUB on BIOS and UEFI, shared hybrid ISO            |
+---------------------------------------------------------------+
```

## Boot flow

1. Firmware boots GRUB from the hybrid ISO: `grub-pc` on legacy BIOS and
   `grub-efi` on UEFI (`--bootloaders "grub-pc,grub-efi"` in
   `config/live-build/build.sh`). The shared menu is implemented by
   `config/hooks/normal/0800-menu.hook.binary`, which rewrites the generated
   `grub.cfg` while preserving live-build's kernel command line, and the
   platform setup lives in `config/bootloaders/grub-pc/config.cfg` as a
   text-only console setup (`terminal_output console`; no graphical
   terminal, splash image, font, video probing or PC-speaker beep). The
   menu has two entries. **Install Eagle OS** is the default on a
   fresh boot, boots with `eagle.installer=1`, and the menu is visible for
   10 seconds. **Boot installed Eagle OS** (`id=eagle-installed`) searches
   for `/etc/eagle-os/installed`, sets the installed disk's `prefix`, and
   loads its `grub.cfg`. When the marker is found, that entry becomes the
   default with `timeout=2` and `timeout_style=hidden`: the installed
   system starts automatically after a 2-second hidden delay on both BIOS
   and UEFI, and holding Esc during those 2 seconds shows the text menu so
   a user can choose Install instead. Both firmwares load `part_gpt`,
   `part_msdos`, `ext2` and `btrfs`; BIOS additionally loads `search`
   (built into the EFI core image), and no `set root=` is used. There are
   no live-session, safe-graphics or extra utility entries.
2. The bootloader loads the custom `-eagle` kernel and its initramfs with the
   `boot=live components ...` command line set by `--bootappend-live` in
   `config/live-build/build.sh` (it includes `live-config.noautologin`).
3. live-boot mounts the squashfs (zstd level 19 by default;
   `COMPRESSION=xz` selects xz) through an overlay; live-config creates the
   live user and applies the locale, keyboard and timezone defaults. The shipped
   `0042-eagle-lock-live-user` component then locks the live user and root, so
   the medium offers no login.
4. `eagle-installer.service` is enabled at `multi-user.target`, gated by
   `ConditionPathExists=/run/live/medium`, ordered after
   `live-config.service` and before `getty@tty1.service` and
   `display-manager.service`, and conflicts with `getty@tty1`. It switches
   the active VT to tty1 (`chvt 1`), runs the installer under
   `setsid --wait --ctty` so tty1 is both its standard stream and its
   controlling terminal (`/dev/tty`), and uses `TTYPath=/dev/tty1`. The
   kernel command line puts `console=ttyS0,115200n8` first and
   `console=tty0` last, so the local VGA console wins and whiptail does
   not draw on serial or an inactive VT. `consoleblank=0` keeps a question
   on screen; `plymouth.enable=0` prevents a splash handoff from leaving
   the VM display black when the installer starts. The
   installer still writes `EAGLE-INSTALLER-READY` to `/dev/ttyS0` for the
   smoke tests. A LightDM
   drop-in (`ConditionKernelCommandLine=!boot=live` and
   `ConditionPathExists=!/run/live/medium`) keeps the display manager
   stopped on the boot medium while it starts normally on the installed
   system.
5. The boot medium has no Plymouth splash; the installed system keeps its
   branded Plymouth theme. Cancelling the installer or a failed
   installation powers the machine off, because there is no live desktop
   to fall back to.

The smoke tests verify the install-only boot path: `scripts/smoke-test.sh`
boots the ISO in QEMU over serial and waits for `EAGLE-INSTALLER-READY`,
which the installer writes to `/dev/console` and `/dev/ttyS0` at startup;
`scripts/uefi-smoke-test.sh` does the same through OVMF.
`scripts/test-boot-menu.sh` runs the GRUB menu hook against a synthetic
`grub.cfg` (validated with `grub-script-check` when installed) and checks
the two-entry text menu, the branch-specific timeouts (10-second visible
menu on a fresh boot; 2-second hidden auto-boot when installed), the
installed-system default, BIOS search loading, harmless `unicode.pf2`
font staging, and the text-only platform setup. `config/live-build/build.sh`
asserts the menu and installed GRUB defaults too. Manual VM testing covers
the rest of the installer, including an installation and the post-install
reboot.

## Source tree

```
eagle-os/
|-- config/
|   |-- branding/                     os-release, lsb-release, issue, motd,
|   |   |                             ascii-logo.txt, wallpapers/, plymouth/,
|   |   |                             grub/, syslinux/, xfce4/
|   |-- bootloaders/                  GRUB text-console setup (BIOS/UEFI)
|   |-- hooks/normal/
|   |   |-- 0050-initramfs-config.hook.chroot minimal live initramfs config
|   |   |-- 0100-branding.hook.chroot identity, theme, hostname, GRUB config
|   |   |-- 0150-initramfs.hook.chroot create and verify trimmed initrd images
|   |   |-- 0200-desktop.hook.chroot  LightDM, launchers, defaults, no autologin
|   |   |-- 0250-security-menu.hook.chroot Eagle Security menu and launchers
|   |   |-- 0275-terminal.hook.chroot QTerminal, Kali-Dark, Kali prompt
|   |   |-- 0300-installer.hook.chroot installer runtime, live account, boot unit
|   |   |-- 0400-locale.hook.chroot   en_US.UTF-8, UTC, US keyboard
|   |   |-- 0500-performance.hook.chroot zram, earlyoom, power, boot pruning
|   |   |-- 0600-hardening.hook.chroot firewall, AppArmor, auditd, sysctl
|   |   |-- 0700-customization.hook.chroot Xfce and terminal defaults
|   |   `-- 0800-menu.hook.binary     GRUB install-only menu rewrite
|   |-- includes.chroot/
|   |   |-- etc/systemd/system/
|   |   |   |-- eagle-installer.service        boot-time installer unit
|   |   |   `-- lightdm.service.d/
|   |   |       `-- 50-eagle-live.conf         no LightDM on the boot medium
|   |   |-- usr/lib/live/config/
|   |   |   |-- 0041-eagle-sudo-password       password-required live sudo
|   |   |   `-- 0042-eagle-lock-live-user      lock the live user and root
|   |   `-- usr/local/bin/
|   |       |-- eagle-info                    system summary tool
|   |       |-- eagle-wallpaper-init          Xfce wallpaper seeder
|   |       |-- eagle-xfdesktop               xfdesktop session wrapper
|   |       |-- eagle-trust-launchers         desktop launcher trust marker
|   |       `-- eagle-installer               guided disk installer (whiptail)
|   |-- kernel/fragment.config        CONFIG_* overrides for the kernel
|   `-- live-build/
|       |-- build.sh                  live-build orchestration
|       |-- packages.list.chroot      base system packages
|       |-- packages-hardware.list.chroot extra drivers and firmware
|       |-- packages-lowram.list.chroot low-RAM services and tools
|       `-- packages-security.list.chroot security and pentest toolkit
|-- scripts/
|   |-- build-kernel.sh               kernel source -> Debian .deb packages
|   |-- build-helpers.sh              Rust helpers -> out/helpers/ (trixie)
|   |-- docker-build.sh               helpers + ISO build in trixie containers
|   |-- test-wallpaper-init.sh        wallpaper seeder regression tests
|   |-- smoke-test.sh                 QEMU boot verification (BIOS)
|   |-- uefi-smoke-test.sh            QEMU/OVMF boot verification (UEFI)
|   `-- lint.sh                       repository checks
|-- tools/eagle-tools/                Rust helper crate (std-only, no unsafe)
|-- .github/workflows/build.yml       CI pipeline
`-- docs/                             release notes and design documents
```

## Build pipeline

`.github/workflows/build.yml` runs on `workflow_dispatch` and on tags matching
`v*`. The workflow has read-only permissions (`contents: read`) and uses a
non-cancelling concurrency group per ref. Publishing to the website is a
separate, manually approved workflow (`publish.yml`).

| Stage | Job | What it does |
| --- | --- | --- |
| 1 | `lint` | Checkout, install `python3-yaml` and `shellcheck`, ensure `cargo`/`rustc`, run `scripts/lint.sh` (required files, `bash -n`, optional shellcheck, XML/SVG and YAML parsing, lowercase package list, ASCII-only policy, branding and crate version consistency, Rust helper tests and a repo-wide grep that rejects legacy product names and the old two-version tagline) |
| 2 | `kernel` | Free disk space, install build deps, restore `out/kernel` from cache, build on cache miss, upload `kernel-debs` artifact (30-day retention) |
| 3 | `iso` | Needs `kernel`; skipped when dispatch target is `kernel`; download `kernel-debs`, run `scripts/docker-build.sh` (builds and tests Rust helpers in a trixie container, then the ISO), upload `iso` artifact (`.iso` + `.sha256`) |
| 4 | Smoke test | Inside the ISO job: install `qemu-system-x86` and `ovmf`, run `scripts/smoke-test.sh` (BIOS) and `scripts/uefi-smoke-test.sh` (UEFI), and upload the `smoke-test-logs` artifact (14-day retention) |
| 5 | Download | No GitHub Release is created: the ISO exceeds the 2 GiB release-asset limit. Users download the `iso` artifact from stage 3. `publish.yml` updates the `website` branch manifest only for an owner-approved run, so the site download section lists approved builds and links to the artifact (or an external URL supplied at approval). |

The kernel cache key combines the series, the exact version (blank on
dispatch = the pinned `6.12.121`) and the hashes of
`config/kernel/fragment.config` and `scripts/build-kernel.sh`. Changing any of those invalidates the cache.

`target=all` (the default) runs kernel then ISO, `target=kernel` skips the ISO
job, and `target=iso` still builds the kernel because the kernel job has no
target filter and the ISO job depends on it.

## Kernel build and packaging

`scripts/build-kernel.sh` is self-contained. Its steps:

1. Resolve variables: `KERNEL_SERIES` (default `6.12`), `KERNEL_VERSION`
   (default: latest of the series), `JOBS` (default `nproc`), `OUT`
   (default `<repo>/out/kernel`), `WORK` (default `<repo>/work-kernel`),
   `KDEB_PKGVERSION` (default `<VERSION_ID>-1` from branding,
   currently `1.0.2-1`).
2. Query `https://cdn.kernel.org/pub/linux/kernel/v6.x/` and pick the highest
   `linux-6.12.<n>.tar.xz`; download it with retries and record its SHA-256.
3. Extract the tarball into `$WORK`.
4. Try the newest `linux-config-6.12_*_amd64.deb` from the Debian pool; unpack
   its generic `config.amd64_none_amd64` file from `/usr/src` (handling `.xz`
   and `.gz`). The cloud, real-time and debug variants are skipped: the cloud
   config has no USB or input stack. If none is found, fall back to
   `x86_64 defconfig` with reduced hardware coverage.
5. Apply `config/kernel/fragment.config` line by line with `scripts/config`.
   Values `y`, `n`, `m`, quoted strings and numeric values are supported.
6. Run `make olddefconfig`, then apply safety checks (disable module
   signature enforcement - signature support itself is selected by the
   lockdown LSM - plus trusted/revocation keys, debug info, GDB scripts, GCC
   plugins and `WERROR`) and run `olddefconfig` again.
7. Copy the final config to `$OUT/config-<VERSION>-eagle` and log its origin.
8. Run `make -j$JOBS bindeb-pkg KDEB_PKGVERSION=...`, collect the resulting
   `.deb` files into `$OUT`, and write `kernel-build-info.txt` with the
   version, series, config origin, build time, release and tarball checksum.

The fragment sets `CONFIG_LOCALVERSION="-eagle"`, disables automatic local
versioning, sets the default hostname to `eagle-os`, enables IKCONFIG, and
builds in squashfs/overlayfs, EFI, virtio, storage, USB, graphics, sound and
networking options. It also enables full preemption with dynamic switching
(`PREEMPT` + `PREEMPT_DYNAMIC`), keeps transparent huge pages in `madvise`
mode, compresses modules with zstd, and builds the common SATA/PATA/SCSI disk
and CD-ROM drivers in. Debug and large-server overhead is trimmed
(`KALLSYMS_ALL=n`, `SLUB_DEBUG=n`, `MAXSMP=n` with `NR_CPUS=64`,
`INIT_ON_ALLOC_DEFAULT_ON=n`); `scripts/build-kernel.sh` gates every one of
these symbols after `olddefconfig`. The `-eagle` suffix in the image package
name is what the ISO builder later looks for.

The build forces `-march=x86-64 -mtune=generic` for the main kernel, the
compressed boot stub and the UEFI EFI stub. `CONFIG_GENERIC_CPU` only supplies
`-mtune=generic`, and the x86 early-boot Makefiles replace `KBUILD_CFLAGS`, so
on distributions whose GCC defaults to x86-64-v3 (for example Ubuntu 25.10)
the decompressor or EFI stub would otherwise contain BMI1/BMI2 instructions
and fault on baseline x86-64 laptops. The script patches both early-boot
Makefiles and then disassembles the compiled decompressor and EFI-stub objects,
failing the build if any BMI/ADX instruction remains.

Staging into the ISO is selective: `config/live-build/build.sh` copies only
`linux-image-<version>-eagle_*.deb` into `config/packages.chroot`. The debug,
headers and `linux-libc-dev` packages stay out of the image (the `-dbg` package
alone is about 1 GB). `lb config` is then told to use the derived
`--linux-packages` / `--linux-flavours` values so live-build installs and
copies that exact kernel.

## ISO assembly flow

`scripts/docker-build.sh` requires Docker and docker group membership. It
checks that `out/kernel/linux-image-*.deb` exists, runs
`scripts/build-helpers.sh` (a `debian:trixie` container installs `rustc` and
`cargo`, runs the Rust tests and writes `out/helpers/`), then runs a second
privileged `debian:trixie` container mounting the repo at `/build` and passing
`KERNEL_DEBS` and `WORK=/build/work/iso`. Inside that container it installs
`live-build`, `debootstrap`, `xorriso`, `squashfs-tools`, `rsync`, SVG tools,
isolinux/syslinux (for live-build's ISO dependency check), GRUB/BIOS and EFI
packages, `shim-signed`, `mtools`, `dosfstools`, `file` and helpers, then calls
`config/live-build/build.sh`. Ownership of `out` and `work` is returned to the
host user afterwards.

`config/live-build/build.sh` (runs as root) does the following:

1. Create a fresh `$WORK` tree and copy `config/` into it. Verify the four
   helper binaries in `out/helpers/` are executable x86-64 ELF files and
   install them over the readable script fallbacks in
   `$WORK/config/includes.chroot/usr/local/bin/`.
2. Stage the single custom kernel image package into `config/packages.chroot`,
   as described above. Derive `KERNEL_PACKAGE` and `KERNEL_FLAVOUR` from the
   newest `linux-image-*` filename; the release must end in `-eagle`.
3. Copy every `config/live-build/packages*.list.chroot` into
   `config/package-lists/` under its original name. Four lists exist today
   (`packages`, `packages-security`, `packages-hardware`, `packages-lowram`);
   the glob allows adding more without changing the build script.
4. Copy `config/branding/` into a staging area at
   `usr/share/eagle/branding-staging`, install every wallpaper PNG under
   `usr/share/backgrounds/eagle`, and centre-crop
   `wallpapers/source/cobalt-halo.png` to the default 1920x1080
   `eagle-wallpaper.png`. A copy is staged as `/boot/grub/themes/eagle/
   background.png` alongside `grub/theme.txt` for optional use, but the
   text-only GRUB menu does not load a theme or splash. Place
   `syslinux/splash.svg` in `config/bootloaders/` for live-build's splash,
   which the plain console menu likewise does not load.
5. Call `lb config` with the options below and then `lb build`.
6. Copy the largest produced ISO to
   `out/eagle-os-<VERSION>-amd64.hybrid.iso` and write its `.sha256`.
7. Verify the squashfs contents with `unsquashfs`: branded `/etc/os-release`,
   codename and version, single Eagle kernel package and `Provides:
   wireguard-modules`, only the matching `/boot` files and module tree,
   unintended units/aliases and pruned autostart entries absent, required
   units and autostart entries present, helper binaries identical to the
   staged x86-64 ELF files, `/usr/bin/gio` present, hostname, Plymouth theme,
   ASCII logo, absence of hardening-runtime's GRUB drop-in, the
   `MODULES=list` initramfs config and performance sysctl overrides, and the
   security/desktop gates.

Key `lb config` options:

| Option | Value / purpose |
| --- | --- |
| `--distribution` / `--architecture` | `trixie` / `amd64` |
| `--binary-images` | `iso-hybrid` (one image for BIOS and UEFI) |
| `--archive-areas` | `main contrib non-free non-free-firmware` |
| `--mirror-*` | `https://deb.debian.org/debian/` for bootstrap, chroot and binary |
| `--image-name` / `--iso-*` | `eagle-os`, "Eagle OS", publisher URL, volume `EAGLE_OS` |
| `--linux-packages` / `--linux-flavours` | derived custom kernel package and `eagle` flavour |
| `--debian-installer` / `--memtest` | `none` (the image uses `eagle-installer`) |
| `--bootappend-live` | `boot=live components live-config.noautologin quiet plymouth.enable=0 loglevel=3 systemd.show_status=0 hostname=eagle-os locales=en_US.UTF-8 timezone=UTC keyboard-layouts=us console=ttyS0,115200n8 console=tty0 consoleblank=0` (serial first, local VGA preferred; Plymouth off on the boot medium) |
| `--bootappend-live-failsafe` | `boot=live components plymouth.enable=0 loglevel=3 systemd.show_status=0 hostname=eagle-os locales=en_US.UTF-8 timezone=UTC keyboard-layouts=us noswap noapic noapm nodma nomce nolapic nomodeset nosmp vga=normal console=tty0 consoleblank=0` (no boot-menu entry uses it now) |
| `--apt-indices` / `--checksums` / `--chroot-squashfs-compression-type` | `false` / `sha256` / `zstd` level 19 (default; `COMPRESSION=xz` optional, `SQUASHFS_LEVEL` optional) |
| `--debootstrap-options` | `--variant=minbase` |
| `--apt-recommends` | `false` when the installed live-build supports it |

`lb config` is left in its default "auto" Secure Boot mode: shim and signed
GRUB are shipped, but the kernel is unsigned, so firmware with Secure Boot
enabled will reject it. See [Secure Boot](#uefi-bios-and-secure-boot) below.

### Chroot hooks

Hooks in `config/hooks/normal/` run in numeric order during the build:

- `0050-initramfs-config.hook.chroot`: keeps the live/installer initramfs
  minimal: writes/verifies `/etc/initramfs-tools/conf.d/99-eagle.conf`
  (`MODULES=list`, `COMPRESS=zstd`) and `/etc/initramfs-tools/modules`
  (VMD, MMC/SDHCI and Realtek card-reader modules), disables
  `auto_add_modules net` in live-boot's initramfs hook, and makes the kms hook
  skip the DRM module bundle in list mode.
- `0100-branding.hook.chroot`: installs `os-release`, `lsb-release`, `issue`,
  `issue.net`, `motd`, wallpaper, ASCII logo, Plymouth theme (set as default via
  `plymouth-set-default-theme -R eagle`, with a `plymouthd.conf` fallback),
  and stages the optional GRUB theme assets (with wallpaper fallback for
  `background.png`) without enabling them. It writes `/etc/default/grub`
  with `GRUB_DEFAULT=0`, `GRUB_TIMEOUT=2`, `GRUB_TIMEOUT_STYLE=hidden`,
  `GRUB_RECORDFAIL_TIMEOUT=2`, distributor "Eagle OS", `quiet splash`,
  `GRUB_DISABLE_OS_PROBER=true`, `GRUB_DISABLE_RECOVERY=true` and
  `GRUB_TERMINAL=console`, with no `GRUB_THEME`, so the installed system
  auto-boots with a hidden 2-second text menu while retaining the Plymouth
  splash (`update-grub` is not run here). It removes hardening-runtime's
  `/etc/default/grub.d/01_hardening.cfg` drop-in, whose appended
  `slab_nomerge slub_debug page_poison nosmt` arguments would slow boot and
  cut usable memory. It also runs
  `chmod -x` on `/etc/grub.d/30_uefi-firmware`, so the installed fallback
  menu contains only Eagle OS (and its Advanced options) with no firmware
  setup shortcut; recovery entries are disabled as well. A rescue shell is
  reached by holding Esc (or Shift) during the first 2 seconds, pressing
  `e` on the Eagle OS entry and appending `systemd.unit=rescue.target`
  (or `single`). The hook sets hostname `eagle-os` and `/etc/hosts`,
  installs the XFCE desktop channel XML and a `profile.d` alias, and
  disables apt daily timers and services.
- `0150-initramfs.hook.chroot`: runs `update-initramfs -c -k all`, checks
  that every installed kernel has a non-empty initrd, enforces a 64 MB size
  limit, and inspects the archive with `lsinitramfs` to reject bundled GPU
  modules or firmware. This matters because live-build's own
  `update-initramfs -u` only updates images that already exist, and a kernel
  installed in the same apt run can otherwise end up with no
  `/boot/initrd.img-*`.
- `0200-desktop.hook.chroot`: configures LightDM (GTK greeter, XFCE session,
  themed greeter) and writes no autologin drop-in (it removes any
  stale `*autologin*` file), places the Firefox and terminal launchers on the
  installed user's desktop (there is no installer launcher), sets default
  applications, enables NetworkManager, Bluetooth and CUPS socket activation,
  and writes the Xfce appearance defaults. The live user's groups come from
  `/etc/live/config.conf.d/eagle.conf`; the shipped
  `0041-eagle-sudo-password` component replaces live-config's NOPASSWD rule
  with a password-required one, and `0042-eagle-lock-live-user` locks the
  account, so the sudo rule is only a fallback. The XFCE and LightDM
  packages stay installed so the installer can copy a complete desktop to the
  target.
- `0250-security-menu.hook.chroot`: creates the **Applications > Eagle
  Security** menu and its submenus, plus 149 curated launchers covering common
  workflows (most CLI tools open a QTerminal with their help text and a ready
  shell; graphical front ends such as Wireshark, Zenmap, Gufw and ClamTK
  start directly, and Metasploit opens a terminal running `msfconsole`). It
  skips tools whose binary is not installed, so
  the menu stays valid, and the remaining packages in the 594-entry toolkit
  are used from a terminal. The menu definition is inserted into
  `/etc/xdg/menus/xfce-applications.menu` so it does not depend on the
  session's `XDG_MENU_PREFIX`.
- `0275-terminal.hook.chroot`: selects QTerminal as
  `x-terminal-emulator`, checks the shipped QTerminal defaults (Kali-Dark
  colour scheme, Fira Code font) and appends the Kali two-line prompt to
  `/etc/skel/.bashrc` and `/root/.bashrc`. The prompt glyphs are written as
  bash `$'\uXXXX'` escapes to keep the repository ASCII-only.
- `0300-installer.hook.chroot`: makes the `eagle-*` helpers and the `0041` /
  `0042` live-config components executable, validates the password-required
  live sudoers rule, writes the installer README, removes Calamares and stale
  live-session files (the `eagle-live-info.service` enablement and the
  installer desktop entry), and enables `eagle-installer.service`. The service
  activates tty1, runs the installer with tty1 as its controlling terminal
  and runs before `display-manager.service`; LightDM is disabled on
  the boot medium by its condition drop-in, and cancelling the installer or a
  failed installation powers the machine off.
- `0400-locale.hook.chroot`: generates `en_US.UTF-8`, sets `LANG` and
  `LANGUAGE`, links `/etc/localtime` to UTC, writes `/etc/timezone`, and sets
  the US pc105 keyboard layout.
- `0500-performance.hook.chroot`: configures zram compressed swap, a single
  earlyoom policy (systemd-oomd is masked), TLP, the low-RAM sysctl/journald
  limits and systemd stop timeouts, and disables boot-time services that are
  not needed on the boot medium (ModemManager, ClamAV daemons and its update
  timer, standalone wpa_supplicant, CUPS daemon in favour of socket
  activation) as well as optional security daemons (firewalld, fail2ban,
  crowdsec, opensnitch, suricata, psad, sshguard, iwd, tor, privoxy,
  tinyproxy, stunnel4, dnscrypt-proxy, dnsmasq, hostapd, pcscd, usbauth,
  tangd, mandos, portsentry, fwknop-server, ferm, dnsproxy,
  snowflake-proxy, redsocks, shorewall, firehol and arno-iptables-firewall).
  It also disables package-enabled mail, proxy, flow, DNS, integrity,
  certificate and hardware-polling daemons/timers/sockets, removes stale
  enablement links and aliases (including `avahi-daemon`, `iodined`,
  `syslog.service` and `smartd.service`), masks `avahi-daemon`, `iodined` and
  `systemd-oomd`, and drops eight system-wide XDG autostart entries
  (including the duplicate `eagle-wallpaper.desktop`; the wallpaper seeder runs
  in-process from `eagle-xfdesktop`) while keeping NetworkManager, Bluetooth,
  the CUPS socket, UFW, auditd, AppArmor and the required Xfce/Eagle autostart
  entries. It also provides a fallback for `99-eagle-performance.conf`. `build.sh` gates these
  invariants in the finished squashfs. Those packages stay installed; start
  the needed unit on demand so the default UFW firewall, ports and 2 GB RAM
  budget are not disturbed.
- `0600-hardening.hook.chroot`: fixes permissions and enables the firewall,
  AppArmor, auditd, kernel/sysctl and sudo/PAM hardening described in
  [SECURITY.md](SECURITY.md); it never installs packages and writes the
  `99-eagle-hardening.conf` fallback.
- `0700-customization.hook.chroot`: mirrors the shipped Xfce, GTK3/GTK4
  (animations disabled) and terminal defaults into the skeleton profile and
  refreshes desktop caches.
- `0800-menu.hook.binary`: runs after the binary stage and rewrites the
  generated `boot/grub/grub.cfg` into a two-entry, text-only install menu:
  **Install Eagle OS** and **Boot installed Eagle OS** (searches for
  `/etc/eagle-os/installed`, sets `prefix` to the installed `/boot/grub`, and
  loads its `grub.cfg`). On a fresh boot it sets `default=0`, `timeout=10`
  and `timeout_style=menu`; when the marker is found it sets
  `default=eagle-installed`, `timeout=2` and `timeout_style=hidden`. It
  keeps live-build's kernel command line (`findiso` and every live-boot
  argument) and flips the default without changing `$root`, so the Install
  entry still resolves `/live/vmlinuz` through the ISO root. No extra
  submenu or utility entries are generated. A copy of `unicode.pf2` is
  still staged next to `config.cfg`, but the text-only setup does not
  load it.

Branding sources are optional in the hooks. A missing asset does not
fail the build.

### Branding and theme layout

| File | Installed as / used for |
| --- | --- |
| `branding/os-release` | `/etc/os-release` (identity, URLs, `ID=eagle`) |
| `branding/lsb-release` | `/etc/lsb-release` |
| `branding/issue`, `issue.net`, `motd` | login banners |
| `branding/ascii-logo.txt` | `/usr/share/eagle/ascii-logo.txt`, printed by `eagle-info` |
| `branding/logo/` | metallic Eagle OS lockup, installed to `/usr/share/eagle` and `/usr/share/pixmaps` |
| `branding/wallpapers/` | six supplied source artworks; `eagle-wallpaper.png` is centre-cropped 1920x1080 from `source/cobalt-halo.png` and is the default desktop wallpaper. A copy is staged as `/boot/grub/themes/eagle/background.png`, but the text-only GRUB menu loads no theme. The stock Xfce wallpaper set is removed at build time. |
| `branding/plymouth/eagle/` | `/usr/share/plymouth/themes/eagle`, default Plymouth theme (crest + progress bar) |
| `branding/grub/theme.txt` | `/boot/grub/themes/eagle/theme.txt` (staged but not enabled; see its README to opt in) |
| `branding/syslinux/splash.svg` | Staged via `config/bootloaders/` for live-build's splash; not loaded by the text-only GRUB menu |
| `branding/xfce4/xfce4-desktop.xml` | XFCE desktop channel settings |

## Rust helper binaries

Four helper commands have zero-dependency Rust implementations in
`tools/eagle-tools/` (edition 2021, `rust-version = "1.75"`, std only, no
`unsafe`): `eagle-info`, `eagle-wallpaper-init`, `eagle-xfdesktop` and
`eagle-trust-launchers`. The readable Bash/Python scripts of the same names
remain in `config/includes.chroot/usr/local/bin/` as fallbacks and reference
implementations; they are never committed as compiled binaries. The crate
contains unit tests for parsing, SHA-256 vectors, memory/disk formatting,
workspace clamping, xfconf property handling and `xrandr` output, plus CLI
integration tests and the shared `scripts/test-wallpaper-init.sh` regression
suite (run against both the Bash fallback and the Rust binary).

`scripts/build-helpers.sh` builds and tests the crate inside a
`debian:trixie` container (rustc/cargo 1.85, matching the image glibc) and
installs the stripped release binaries in `out/helpers/`; `--native` builds on
a trixie host instead. `scripts/docker-build.sh` runs it before the ISO
container, and `build.sh` stages the binaries over the script fallbacks,
checking x86-64 ELF headers. The finished squashfs is gated for identical
ELF helpers. `eagle-trust-launchers` runs `gio set` on live-session desktop
files, so `libglib2.0-bin` (which provides `/usr/bin/gio`) is in
`packages.list.chroot` and gated in the image.

`eagle-xfdesktop` calls the shared wallpaper seeder in-process instead of
forking `eagle-wallpaper-init`, the seeder reuses its successful xfconf probe
as the property listing, and `cmd::is_executable` caches the process's
effective IDs from `/proc/self/status`. The release profile uses fat LTO, one
codegen unit, stripped symbols, `debug = false` and `panic = "abort"`. These
changes remove Python startup from the launcher-trust path and avoid extra
processes at desktop start; the installer and live-config components remain
shell scripts.

## Installer design

`config/includes.chroot/usr/local/bin/eagle-installer` is a destructive,
interactive `whiptail` script. It refuses to run outside the live boot
environment (it checks `/run/live/medium`) and re-executes through `sudo` if
needed. The script's main flow:

1. Detect the environment (`systemd-detect-virt --vm`, firmware strings,
   hypervisor CPU flag) and boot medium (`findmnt` on `/run/live/medium`).
   If a root filesystem labelled `eagle-root` contains
   `/etc/eagle-os/installed` (mounted read-only to check), show an existing
   installation warning with **No** as the default; declining powers off.
2. Welcome, showing the detected environment (virtual machine type or
   physical machine), boot medium, and that installation is destructive.
   Then collect language (English, `en_US.UTF-8`), keyboard layout, time
   zone, hostname and optional domain, and the first user account
   (username, full name, password). The password must be 8-128 characters,
   must not be blank and must not contain or equal the username; class and
   dictionary checks are not applied, matching Kali.
3. Confirm that the data has been backed up.
4. Pick a disk from `lsblk` (loop, zram, optical and RAM devices are hidden)
   and refuse the disk that holds the running boot medium. The menu shows
   the detected environment and each disk's size/model, and in a VM explains
   that it lists disks attached to the VM (including any passed-through
   physical disk).
5. Choose `erase` (whole disk) or `partition` (existing partition as `/`).
   The erase warning shows the environment, disk identity, and whether the
   disk already contains Eagle OS; the typed device-path confirmation
   follows. The partition confirmation also names the environment.
6. Confirm the boot mode. On UEFI firmware, choose UEFI (recommended) or BIOS;
   in partition mode UEFI asks for an existing vfat EFI system partition.
   Erase mode creates a 512 MB EFI system partition for UEFI or a 1 MB BIOS
   boot partition for BIOS.
7. Choose `ext4` (default) or `btrfs`; format the root (and a fresh ESP) with
   labels `eagle-root` / `eagle-ESP`.
8. Partitioning uses `sgdisk` (new GPT, `ef00`/`ef02` boot partition, `8300`
   root), followed by `partprobe` and `udevadm settle`.
9. Review the installation summary (including detected environment and boot
   medium), then take the destructive confirmations.
10. Copy the system with `rsync -aHAX --info=progress2`, excluding virtual
    filesystems, `/live`, `/boot/efi`, `/target` and the installer log. If
    the target has no kernel, copy `vmlinuz`/`initrd` from the boot medium.
11. Bind pseudo filesystems, write `/etc/fstab` by UUID (`defaults,noatime`,
    plus the ESP at `/boot/efi`), then finalize the target: apply locale,
    keyboard, time zone, hostname and domain; create the user with the full
    name in the `sudo` group and lock root; remove live artifacts and
    autologin; generate a fresh machine-id; install GRUB in a `chroot`
    (`grub-install --target=x86_64-efi --efi-directory=/boot/efi --removable`
    for UEFI, or `grub-install --target=i386-pc <disk>` for BIOS) and run
    `update-grub`. On UEFI it also adds an `Eagle OS` NVRAM entry with
    `efibootmgr`, captures the entry created by this install, moves that
    entry to the front of `BootOrder`, and logs a warning without failing
    the install if firmware rejects or ignores the change; stale Eagle OS
    entries are never promoted, and the removable
    `\EFI\BOOT\BOOTX64.EFI` loader remains the fallback. After
    GRUB is installed it writes `/etc/eagle-os/installed` on the target
    (version, timestamp, environment, disk, root, filesystem), which the ISO
    boot menus use to detect the installation. It then writes the target
    defaults, removes hardening-runtime's GRUB drop-in, removes the live
    `99-eagle.conf` initramfs drop-in, resets `/etc/initramfs-tools/modules`
    to the default template, and regenerates the initramfs in full `MODULES=most`
    mode so the installed system keeps complete hardware and Plymouth coverage.
    The installed `/etc/default/grub`
    (from the branding hook) hides the menu with a 2-second console timeout,
    so the installed system boots automatically; holding Esc during that
    delay shows the plain text GRUB menu.
12. Show the completion menu with **Power off (recommended)** (default),
    **Reboot now**, and **Show boot instructions** (per-hypervisor ISO
    detach steps). The installer never ejects the live optical device while
    the running system still uses it. All output is appended to
    `/var/log/eagle-installer.log`; failures copy the log to the target when
    it is mounted, display it in a textbox, discard the target (removing
    `policy-rc.d` and unmounting `/target`), and power off.

Before the destructive phase the installer runs as a reversible wizard: every
step returns `0` to continue or `10` for **Back**, and a history stack restores
the previous step while keeping answers in globals for reuse. **Back** on the
first Welcome screen (or the existing-installation warning, which defaults to
**No**) cancels with an "Installation cancelled" message and powers off,
because there is no live desktop to fall back to. Destructive work
(partitioning, formatting and copying) runs only after the wizard's final
confirmation. A successful poweroff/reboot also discards the target cleanly;
if a requested reboot fails, the installer falls back to powering off.

The user password is hashed with `openssl passwd -6` and written with
`chpasswd -e` inside the chroot, bypassing the target's PAM policy.

Sanitization removes
`/etc/sudoers.d/live`, `/etc/sudoers.d/eagle-live`, `/var/lib/live` and the
live `machine-id`, and comments out any LightDM autologin lines. An installed
user therefore gets normal password-based sudo through the `sudo` group, not
the boot medium's temporary sudo rule.

## Low-resource design

The image targets roughly 2 GB of RAM and a small boot footprint. Measures that
are implemented in this repository:

- `minbase` debootstrap variant, `--apt-recommends false` when supported,
  `--apt-indices false`, and zstd level 19 squashfs compression (`COMPRESSION=xz`
  remains available as an override).
- The kernel fragment builds common storage drivers and live filesystems in,
  enables full preemption and THP `madvise`, compresses modules with zstd, and
  disables `KALLSYMS_ALL`, `SLUB_DEBUG`, `MAXSMP` and `INIT_ON_ALLOC_DEFAULT_ON`.
- The live/installer initramfs runs in `MODULES=list` mode with `COMPRESS=zstd`
  and a short storage module list; the 0050 hook strips live-boot's network
  module autodetection and the kms DRM bundle, and 0150 enforces a 64 MB limit
  with no GPU firmware or modules. The 1.0.1 initrd was 132 MB. The installer
  restores full `MODULES=most` coverage for the installed system.
- Xfce, Firefox and GTK defaults reduce startup and idle work: GTK animations
  and desktop zoom are off, Firefox uses 2 content processes with bounded disk
  and memory caches plus prefetch/predictor/speculative connections disabled,
  and the duplicate wallpaper autostart entry is removed.
- `zram-tools` provides compressed swap in RAM (`ALGO=zstd`, `PERCENT=50`,
  `PRIORITY=100`), enabled by `0500-performance.hook.chroot`. `vm.swappiness`
  is raised to 100 and `vm.page-cluster` is 0, so the kernel prefers compressed
  swap over dropping page cache.
- `earlyoom` watches available memory and free swap. It acts only when both
  are low: SIGTERM below 5% available memory and 25% free swap, SIGKILL below
  3% memory and 10% swap (`-m 5,3 -s 25,10`). It avoids the desktop session
  processes and prefers browsers as victims.
- `journald` runs with `Storage=volatile` and a 32 MB runtime cap, so logs stay
  in RAM and never grow on the boot medium.
- TLP applies conservative AC/battery profiles, while `thermald` and
  `irqbalance` handle thermal throttling and interrupt distribution.
- apt daily timers, `man-db.timer`, `e2scrub_all.timer`, Avahi and
  `NetworkManager-wait-online.service` are disabled or masked to cut boot time
  and background wakeups. PostgreSQL, pulled in by Metasploit, is also disabled
  at boot; start it on demand with `systemctl start postgresql` for `msfdb`.
- Optional security daemons from the expanded toolkit (IDS/IPS engines,
  alternative firewalls, proxies, `tor`, wireless AP services, smartcard
  daemons and ClamAV's signature-update timer) are installed but disabled at
  boot for the same reason; start them with `systemctl start`.
- XFCE compositing is disabled by default in `xfwm4.xml`, the panel is a
  single 28 px bar, and session restore is off.
- Only the kernel image package is staged; debug symbols and headers are kept
  out of the ISO.

zram is the only swap while the installer runs; the installer does not create a
disk swap file on the target. There is no persistence layer, so changes made to
the boot medium are discarded on reboot.

## Hardware compatibility

`packages-hardware.list.chroot` complements the base list for laptop hardware:

- `xserver-xorg-video-all` and `xserver-xorg-input-all` pull the common Intel,
  AMD, modesetting, NVIDIA (nouveau) and input drivers, with libinput and
  synaptics support.
- Firmware packages from `non-free-firmware` cover Intel Wi-Fi, MediaTek,
  Broadcom, AMD GPUs and related radios; Intel/AMD microcode comes from the
  base list.
- WWAN modems use ModemManager with `libmbim`/`libqmi` and `usb-modeswitch`;
  Logitech Unifying receivers are supported by Solaar.
- `lm-sensors`, `smartmontools`, `nvme-cli`, `hdparm` and `udisks2` cover
  sensors, disk health and removable media.
- `exfatprogs`, `f2fs-tools` and `xfsprogs` add filesystems that the base
  image does not include.
- TLP is the power daemon; `power-profiles-daemon` is not installed:
  the two conflict. Charge thresholds stay commented out
  until the user confirms support with `tlp-stat -b`.

## Security toolset strategy

`packages-security.list.chroot` adds 594 package entries: 144 core tools
plus a 450-package extended toolkit (385 entries from 1.0 plus 65 added in
1.0.1). Together they cover reconnaissance and
network analysis, SMB/LDAP, web testing and exploitation, packet capture
and TLS interception, wireless/RF/SDR, password attacks and cryptanalysis,
forensics and incident response, reverse engineering and fuzzing,
anonymity and tunnels, hardware/embedded/smartcard security, and host
hardening/network defence. All are Debian trixie packages except
`metasploit-framework`; 149 curated menu launchers cover common workflows,
and optional daemons are disabled at boot. See
[SECURITY_TOOLS.md](SECURITY_TOOLS.md) for the category breakdown and
usage notes.

Debian trixie is authoritative. `config/archives/kali.list.chroot` adds Kali
rolling only as a build-time source for `metasploit-framework` and PowerShell
7, with `kali.pref.chroot` pinning all Kali packages to priority 100 so Debian
always wins when both archives have a package. `libaio1t64` and `powershell`
have narrow pin-500 exceptions because Metasploit needs a newer `libaio1t64`
than trixie ships and trixie does not ship PowerShell; Kali's `libicu78` is
pinned out so PowerShell uses Debian's `libicu76`. The Kali key
is an ASCII-armored public key in `config/archives/kali.key.chroot`; live-build
installs it as `/etc/apt/trusted.gpg.d/kali.key.chroot.asc` for the chroot
pass. The source, pin and key are chroot-only and are removed before the
binary stage, so the installed system tracks Debian alone. Removing the
security and desktop lists and the `config/archives/kali.*` files returns the
image to a Debian-only toolset.

`build.sh` copies every `packages*.list.chroot` file into live-build's
`config/package-lists/`, so the base, security, hardware and low-RAM lists are
staged independently.

## UEFI, BIOS and Secure Boot

One hybrid ISO serves both firmware paths with GRUB: `grub-pc` for legacy
BIOS and `grub-efi` for UEFI. The installer matches the boot mode it detects
via
`/sys/firmware/efi` and installs the corresponding GRUB target. In BIOS mode
on a GPT disk, GRUB needs a small `ef02` BIOS boot partition; erase mode
creates a 1 MB one automatically, while a pre-existing GPT disk used in
partition mode must already have one.

The custom kernel is built with module signature support but enforcement off
(`CONFIG_MODULE_SIG=y`, `CONFIG_MODULE_SIG_FORCE=n`, `MODULE_SIG_ALL=n`), no
trusted/revocation keys and no debug info. Shim and signed GRUB are included
(live-build's default "auto" Secure Boot mode), but the kernel and its modules
are unsigned, so firmware with Secure Boot enabled will reject the kernel.
Disable Secure Boot to boot Eagle OS; signing the kernel is not implemented.

On UEFI installs the installer writes GRUB's removable fallback loader
(`\EFI\BOOT\BOOTX64.EFI`) and, when `efibootmgr` is available and the firmware
accepts NVRAM changes, also creates an `Eagle OS` boot entry and promotes the
entry created by this install (identified by comparing the boot entries before
and after creation) to the front of `BootOrder`. It reads `BootOrder` back and
logs a warning if the firmware rejected or rewrote the change; the removable
loader still provides a boot path on firmware that ignores NVRAM boot order.
