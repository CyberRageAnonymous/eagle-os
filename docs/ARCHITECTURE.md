# Architecture

This document explains how 18 & 19 OS is assembled from the files in this
repository. For commands, see [BUILD.md](BUILD.md); for end-user steps, see
[USAGE.md](USAGE.md).

## System layers

The image is a standard live-build "live" system with a custom kernel and a
branding layer on top:

```
+---------------------------------------------------------------+
|  XFCE 4 desktop (LightDM greeter, Arc Dark / Papirus, PipeWire) |
+---------------------------------------------------------------+
|  Debian trixie userland (minbase + XFCE + tools + firmware)    |
+---------------------------------------------------------------+
|  live-boot / live-config + initramfs (squashfs, overlayfs)     |
+---------------------------------------------------------------+
|  Custom Linux 6.12.y kernel (Debian config + 18-19 fragment)   |
+---------------------------------------------------------------+
|  Firmware: BIOS (isolinux) or UEFI (GRUB), shared hybrid ISO   |
+---------------------------------------------------------------+
```

The boot path is: firmware loads isolinux (BIOS) or GRUB (UEFI), the kernel
and initramfs start, live-boot mounts the squashfs through an overlay, and
live-config creates the `user` account and applies the locale/keyboard/timezone
defaults. LightDM then presents the login screen.

## Source tree

```
18-19-os/
|-- config/
|   |-- branding/                     os-release, lsb-release, issue, motd,
|   |   |                             ascii-logo.txt, wallpapers/, plymouth/,
|   |   |                             grub/, syslinux/, xfce4/
|   |-- hooks/normal/
|   |   |-- 0100-branding.hook.chroot identity, theme, hostname, GRUB config
|   |   |-- 0200-desktop.hook.chroot  LightDM, sudoers, launchers, defaults
|   |   `-- 0300-installer.hook.chroot installer runtime, live greeting
|   |-- includes.chroot/usr/local/bin/
|   |   |-- 18-19-info                system summary tool
|   |   `-- 18-19-installer           guided disk installer (whiptail)
|   |-- kernel/fragment.config        CONFIG_* overrides for the kernel
|   `-- live-build/
|       |-- build.sh                  live-build orchestration
|       `-- packages.list.chroot      exact package names, one per line
|-- scripts/
|   |-- build-kernel.sh               kernel source -> Debian .deb packages
|   |-- docker-build.sh               ISO build in debian:trixie container
|   |-- smoke-test.sh                 QEMU boot verification
|   `-- lint.sh                       repository checks
|-- .github/workflows/build.yml       CI pipeline
`-- docs/                             release notes and design documents
```

## Build pipeline

`.github/workflows/build.yml` runs on `workflow_dispatch` and on tags matching
`v*`. The workflow has `contents: write` permission and uses a non-cancelling
concurrency group per ref.

| Stage | Job | What it does |
| --- | --- | --- |
| 1 | `lint` | Checkout, install `python3-yaml` and `shellcheck`, run `scripts/lint.sh` (required files, `bash -n`, optional shellcheck, XML/SVG and YAML parsing, lowercase package list, ASCII-only policy, branding consistency) |
| 2 | `kernel` | Free disk space, install build deps, restore `out/kernel` from cache, build on cache miss, upload `kernel-debs` artifact (30-day retention) |
| 3 | `iso` | Needs `kernel`; skip when dispatch target is `kernel`; download `kernel-debs`, run `scripts/docker-build.sh`, upload `iso` artifact (`.iso` + `.sha256`) |
| 4 | Smoke test | Inside the ISO job: install `qemu-system-x86`, run `scripts/smoke-test.sh`, print the tail of the log |
| 5 | Release | Tag builds only (`refs/tags/v*`): split the ISO into 1900 MB parts, write a checksum and publish with `gh release create` using `docs/RELEASE_NOTES.md` |

The kernel cache key combines the series, the exact version (blank for
dispatch = latest of the series) and the hashes of `config/kernel/fragment.config`
and `scripts/build-kernel.sh`. Changing either invalidates the cache.

## Kernel build flow

`scripts/build-kernel.sh` is intentionally self-contained. Its steps:

1. Resolve variables: `KERNEL_SERIES` (default `6.12`), `KERNEL_VERSION`
   (default: latest of the series), `JOBS` (default `nproc`), `OUT`
   (default `<repo>/out/kernel`), `WORK` (default `<repo>/work-kernel`),
   `KDEB_PKGVERSION` (default `1.0-1`).
2. Query `https://cdn.kernel.org/pub/linux/kernel/v6.x/` and pick the highest
   `linux-6.12.<n>.tar.xz`; download it with retries and record its SHA-256.
3. Extract the tarball into `$WORK`.
4. Try the newest `linux-config-6.12_*_amd64.deb` from the Debian pool; unpack
   its amd64 config from `/usr/src` (handling `.xz` and `.gz`). If none is
   found, fall back to `x86_64 defconfig` with reduced hardware coverage.
5. Apply `config/kernel/fragment.config` line by line with `scripts/config`.
   Values `y`, `n`, `m`, quoted strings and numeric values are supported.
6. Run `make olddefconfig`, then apply a hard safety net (disable module
   signing, trusted/revocation keys, debug info, GDB scripts, GCC plugins and
   `WERROR`) and run `olddefconfig` again.
7. Copy the final config to `$OUT/config-<VERSION>-18-19` and log its origin.
8. Run `make -j$JOBS bindeb-pkg KDEB_PKGVERSION=...`, collect the resulting
   `.deb` files into `$OUT`, and write `kernel-build-info.txt` with the
   version, series, config origin, build time, release and tarball checksum.

The fragment sets `CONFIG_LOCALVERSION="-18-19"`, disables automatic local
versioning, sets the default hostname to `18-19-os`, enables IKCONFIG, and
builds in squashfs/overlayfs, EFI, virtio, storage, USB, graphics, sound and
networking options. The `-18-19` suffix in the image package name is what the
ISO builder later looks for.

## ISO assembly flow

`scripts/docker-build.sh` requires Docker and docker group membership. It
checks that `out/kernel/linux-image-*.deb` exists, then runs a
`debian:trixie` container with `--privileged`, mounting the repo at `/build`
and passing `KERNEL_DEBS` and `WORK=/build/work/iso`. Inside the container it
installs `live-build`, `debootstrap`, `xorriso`, `squashfs-tools`, `rsync`,
SVG tools, isolinux/syslinux, GRUB/BIOS and EFI packages, `shim-signed`,
`mtools`, `dosfstools` and helpers, then calls `config/live-build/build.sh`.
Ownership of `out` and `work` is returned to the host user afterwards.

`config/live-build/build.sh` (runs as root) does the following:

1. Create a fresh `$WORK` tree and copy `config/` into it.
2. Stage every kernel `.deb` into `config/packages.chroot` so the custom
   kernel is installed as a local package. Derive `KERNEL_PACKAGE` and
   `KERNEL_FLAVOUR` from the newest `linux-image-*` filename; the release must
   end in `-18-19`.
3. Copy `packages.list.chroot` to `config/package-lists/18-19.list.chroot`.
4. Copy `config/branding/` into a staging area at
   `usr/share/18-19/branding-staging`, render the wallpaper SVG to 1920x1080,
   2560x1440 and 3840x2160 PNGs, render the GRUB theme background, and copy
   `grub/theme.txt`. Place `syslinux/splash.svg` in `config/bootloaders/`;
   live-build renders it for isolinux (640x480) and GRUB (800x600).
5. Call `lb config` with the options below and then `lb build`.
6. Copy the largest produced ISO to
   `out/18-19-os-<VERSION>-amd64.hybrid.iso` and write its `.sha256`.
7. Verify the squashfs contents with `unsquashfs -cat`: branded `/etc/os-release`,
   hostname `18-19-os`, the plymouth theme and the ASCII logo.

Key `lb config` options:

| Option | Value / purpose |
| --- | --- |
| `--distribution` / `--architecture` | `trixie` / `amd64` |
| `--binary-images` | `iso-hybrid` (one image for BIOS and UEFI) |
| `--archive-areas` | `main contrib non-free non-free-firmware` |
| `--mirror-*` | `https://deb.debian.org/debian/` for bootstrap, chroot and binary |
| `--image-name` / `--iso-*` | `18-19-os`, "18 & 19 OS", publisher URL, volume `18_19_OS` |
| `--linux-packages` / `--linux-flavours` | derived custom kernel package and `18-19` flavour |
| `--debian-installer` / `--memtest` | `none` (the image uses `18-19-installer`) |
| `--bootappend-live` | `boot=live components quiet splash hostname=18-19-os locale=en_US.UTF-8 timezone=UTC keyboard-layouts=us console=tty0 console=ttyS0,115200n8` |
| `--bootappend-live-failsafe` | same base plus `noswap noapic noapm nodma nomce nolapic nomodeset nosmp vga=normal` |
| `--apt-indices` / `--checksums` / `--compression` | `false` / `sha256` / `xz` |
| `--debootstrap-options` | `--variant=minbase` |
| `--apt-recommends` | `false` when the installed live-build supports it |

`lb config` runs in "auto" Secure Boot mode: shim and signed GRUB are shipped,
but the kernel is unsigned, so Secure Boot must be disabled on the target
machine.

### Chroot hooks

Hooks run in numeric order inside the build:

- `0100-branding.hook.chroot`: installs `os-release`, `lsb-release`, `issue`,
  `issue.net`, `motd`, wallpaper, ASCII logo, plymouth theme (set as default via
  `plymouth-set-default-theme -R 18-19`, with a `plymouthd.conf` fallback),
  GRUB theme (with wallpaper fallback for `background.png`), writes
  `/etc/default/grub` (timeout 5, distributor "18 & 19 OS", `quiet splash`,
  theme path; `update-grub` is deliberately not run here), sets hostname
  `18-19-os` and `/etc/hosts`, installs the XFCE desktop channel XML and a
  `profile.d` alias, and disables apt daily timers.
- `0200-desktop.hook.chroot`: configures LightDM (GTK greeter, XFCE session,
  no autologin, themed greeter), places the installer launcher on the desktop,
  sets default applications, enables NetworkManager, Bluetooth and CUPS, and
  installs the live sudoers rule `user ALL=(ALL) NOPASSWD: ALL`.
- `0300-installer.hook.chroot`: makes `18-19-*` tools executable, writes the
  installer README, removes Calamares config, registers the system desktop
  entry, and installs the `18-19-live-info.service` unit that prints the boot
  greeting on tty1 only when running from the live medium.

All three hooks treat branding source files as optional so a missing asset
never breaks a build.

### Boot branding files

| File | Installed as / used for |
| --- | --- |
| `branding/os-release` | `/etc/os-release` (identity, URLs, `ID=eighteennineteen`) |
| `branding/issue`, `issue.net`, `motd` | login banners |
| `branding/ascii-logo.txt` | `/usr/share/18-19/ascii-logo.txt`, printed by `18-19-info` |
| `branding/wallpapers/18-19-wallpaper.svg` | desktop PNGs and GRUB/plymouth backgrounds |
| `branding/plymouth/18-19/` | `/usr/share/plymouth/themes/18-19`, default plymouth theme |
| `branding/grub/theme.txt` | `/boot/grub/themes/18-19/theme.txt` |
| `branding/syslinux/splash.svg` | isolinux/GRUB boot splash via `config/bootloaders/` |
| `branding/xfce4/xfce4-desktop.xml` | XFCE desktop channel settings |

## Installer design

`config/includes.chroot/usr/local/bin/18-19-installer` is a destructive,
interactive `whiptail` script. It refuses to run outside a live session (it
checks `/run/live/medium`) and requires root (it re-executes through `sudo`).
Its main flow:

1. Pick a disk from `lsblk` (loop, zram, optical and RAM devices are hidden)
   and refuse the disk that holds the running live medium.
2. Choose `erase` (whole disk) or `partition` (existing partition as `/`).
   Erase requires reading every warning and typing the exact device path.
3. Optionally choose UEFI when `/sys/firmware/efi` exists; erase mode creates a
   512 MB EFI system partition, BIOS mode creates a 1 MB BIOS boot partition.
   Partition mode can reuse an existing vfat EFI partition.
4. Choose `ext4` (default) or `btrfs`; format the root (and a fresh ESP) with
   labels `18-19-root` / `18-19-ESP`.
5. Partitioning uses `sgdisk` (new GPT, `ef00`/`ef02` boot partition, `8300`
   root), followed by `partprobe` and `udevadm settle`.
6. Copy the system with `rsync -aHAX --info=progress2`, excluding virtual
   filesystems, `/live`, `/boot/efi`, `/target` and the installer log. If the
   target has no kernel, copy `vmlinuz`/`initrd` from the live medium.
7. Bind pseudo filesystems, write `/etc/fstab` by UUID (`defaults,noatime`,
   plus the ESP at `/boot/efi`), set hostname and create the first user
   (added to the `sudo` group, root password locked).
8. Write target `/etc/default/grub`, purge live-boot packages (best effort),
   update initramfs, then install GRUB inside a `chroot`:
   `grub-install --target=x86_64-efi --efi-directory=/boot/efi --removable`
   for UEFI or `grub-install --target=i386-pc <disk>` for BIOS, then
   `update-grub`.
9. Offer to reboot. All output is appended to
   `/var/log/18-19-installer.log`; failures display that log in a textbox and
   the EXIT trap always unmounts `/target`.

## Security notes

- The kernel is built with `CONFIG_MODULE_SIG=n` and no trusted keys, so it and
  its modules are unsigned. Shim and signed GRUB are present, but firmware with
  Secure Boot enabled will reject the unsigned kernel: disable Secure Boot.
- The live user `user` has passwordless sudo through
  `/etc/sudoers.d/18-19-live` (`NOPASSWD: ALL`). That file is part of the image
  and is copied by the installer, so an installed user named `user` also gets
  passwordless sudo; review it after installation if you want password prompts.
- The installer is deliberately destructive and asks for multiple
  confirmations; it cannot install onto the device that holds the live medium.
- apt daily upgrade timers are disabled inside the live image to keep the
  session stable; updates on an installed system are a manual `apt` task.
