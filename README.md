# Eagle OS

**Built to fly.**

Eagle OS 1.0 "Genesis" is an installable Debian 13 (trixie) XFCE live system
with its own Linux 6.12.y LTS kernel, a guided terminal installer and a
consistent identity. The image is assembled with live-build inside a Debian
trixie container and produced by GitHub Actions.

[![Build Eagle OS](https://github.com/CyberRageAnonymous/eagle-os/actions/workflows/build.yml/badge.svg)](https://github.com/CyberRageAnonymous/eagle-os/actions/workflows/build.yml)

## Key features

| Area | What is included |
| --- | --- |
| Base | Debian 13 (trixie), amd64, `main contrib non-free non-free-firmware` |
| Kernel | Custom Linux 6.12.y LTS from kernel.org, Debian-derived config plus a config fragment, `-eagle` localversion |
| Desktop | XFCE 4, LightDM, Arc Dark / Papirus Dark, PipeWire, Firefox ESR |
| Customization | Preconfigured panel, Whisker menu, shortcuts, terminal palette, JetBrains Mono, dark GTK/XFCE defaults |
| Low-RAM | zram compressed swap (zstd, 50% of RAM), `earlyoom`, TLP power tuning, small volatile journal, trimmed background services |
| Hardware | Full Xorg input/video drivers, firmware for Wi-Fi/GPU/MediaTek, WWAN modem tools, sensors, NVMe/SMART and extra filesystems |
| Security | 91-package Kali-style toolkit for recon, web, wireless, passwords, forensics, reverse engineering and anonymity, plus Metasploit from a strictly pinned Kali source |
| Boot | One hybrid ISO: isolinux for BIOS, GRUB for UEFI, Plymouth splash |
| Identity | Branded `/etc/os-release`, motd, wallpapers, GRUB theme, `eagle-info` |
| Installer | `whiptail` guided copy-to-disk with GRUB setup for BIOS or UEFI |
| Build | Lint -> kernel -> ISO -> QEMU smoke test -> tagged release |

No screenshots are bundled in this repository. The real branding sources are in
`config/branding/` (metallic logo, wallpapers, boot splash, Plymouth and GRUB themes, XFCE
settings).

## System requirements

- amd64 (x86_64) PC; legacy BIOS and UEFI boot are both supported.
- 2 GB RAM target (the QEMU smoke test boots the image with 2 GB). More RAM is
  better for the desktop and for compiling packages after installation.
- A USB stick for the live image, and several GB of free disk space for an
  installed system.
- Secure Boot must be disabled: the custom kernel is unsigned.

## Quick start

1. Download `eagle-os-1.0-amd64.hybrid.iso` from
   [Releases](https://github.com/CyberRageAnonymous/eagle-os/releases).
   Releases over GitHub's 2 GB per-asset limit are attached as split parts;
   join and verify them first:

   ```bash
   cat eagle-os-1.0-amd64.hybrid.iso.part-* > eagle-os-1.0-amd64.hybrid.iso
   sha256sum -c eagle-os-1.0-amd64.hybrid.iso.sha256
   ```

2. Write the ISO to a USB stick in DD/image mode:

   ```bash
   sudo dd if=eagle-os-1.0-amd64.hybrid.iso of=/dev/sdX bs=4M \
       status=progress oflag=sync
   ```

   Replace `/dev/sdX` with your device and confirm it with `lsblk`. Any image
   writer works (balenaEtcher, Rufus in DD mode, GNOME Disks).

3. Boot the stick and select **Eagle OS Live**. A fail-safe entry is available
   for problematic graphics hardware. The live session uses the standard
   live-config defaults: user `user`, password `live`. Run `eagle-info` in a
   terminal for a system summary.

4. Start **Install Eagle OS** from the desktop, or run:

   ```bash
   sudo eagle-installer
   ```

   See [USAGE.md](docs/USAGE.md) for the full installer walkthrough. The
   installer is destructive and asks you to type the target device path before
   it changes anything.

## Documentation

- [Architecture](docs/ARCHITECTURE.md) - boot flow, kernel packaging, live-build
  stages, branding, installer and low-resource design
- [Build guide](docs/BUILD.md) - prerequisites, CI dispatch, local builds,
  kernel version resolution and troubleshooting
- [Usage](docs/USAGE.md) - live session, networking, installation, first boot,
  XFCE, updates and recovery
- [Troubleshooting](docs/TROUBLESHOOTING.md) - boot, graphics, firmware,
  installer, low-RAM tips and QEMU smoke test
- [Security tools](docs/SECURITY_TOOLS.md) - what is present and how to add more
- [Release notes](docs/RELEASE_NOTES.md) - 1.0 (Genesis) highlights

## Build targets

The GitHub Actions workflow is triggered by `workflow_dispatch` with a `target`
choice of `all` (default), `kernel` or `iso`, and by tags matching `v*`.

```bash
gh workflow run build.yml -f target=all
gh workflow run build.yml -f target=kernel
gh workflow run build.yml -f target=iso -f kernel_version=6.12.48
gh run watch
gh run download <run-id> -n iso
```

`target=kernel` builds and uploads only the kernel packages. The kernel job
always runs, so `target=iso` still builds the kernel and then the ISO. An
optional `kernel_version` pins an exact 6.12.y release; blank means latest of
the series. Locally use `make lint`, `make kernel`, `make docker-iso`,
`make iso` and `make smoke`; `make help` lists them all.

## Repository layout

```
eagle-os/
|-- config/
|   |-- branding/                 identity, wallpaper, Plymouth, GRUB, XFCE
|   |-- bootloaders/              isolinux/syslinux menu templates
|   |-- hooks/normal/             chroot hooks (branding, initramfs, desktop,
|   |                             installer, locale)
|   |-- includes.chroot/          files baked into the image (usr/local/bin)
|   |-- kernel/fragment.config    kernel CONFIG_* overrides
|   `-- live-build/
|       |-- build.sh              live-build orchestration
|       `-- packages.list.chroot  exact package names, one per line
|-- scripts/
|   |-- build-kernel.sh           kernel source -> Debian .deb packages
|   |-- docker-build.sh           containerized ISO build
|   |-- smoke-test.sh             headless QEMU boot verification
|   `-- lint.sh                   static checks
|-- .github/workflows/build.yml   lint -> kernel -> ISO -> smoke -> release
|-- docs/                         user and design documentation
|-- Makefile                      local orchestration targets
|-- LICENSE                       MIT license
`-- README.md                     this file
```

## License

Project code is MIT licensed (see [LICENSE](LICENSE)). The Linux kernel is
GPL-2.0; Debian packages carry their own licenses under
`/usr/share/doc/<package>/copyright`.
