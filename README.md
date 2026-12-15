# Eagle OS 1.0 "Genesis"

**Built to fly.**

Eagle OS 1.0 "Genesis" is a live and installable, fully English XFCE
system based on Debian 13 (trixie), with a custom
`6.12.121-eagle` kernel, a guided terminal installer, and a broad
penetration-testing and forensics toolkit. It targets modest hardware:
2 GB of RAM is usable, 4 GB is recommended.

The default wallpaper is the cobalt "cobalt-halo" artwork (six supplied
wallpapers plus the generated `eagle-wallpaper.png` default alias ship
with the image); the boot splash, GRUB theme, and
desktop use the same identity. See `config/branding/` in the repository
for the artwork sources.

[![Build Eagle OS](https://github.com/CyberRageAnonymous/eagle-os/actions/workflows/build.yml/badge.svg)](https://github.com/CyberRageAnonymous/eagle-os/actions/workflows/build.yml)

## Download

Release assets are published on the
[GitHub Releases page](https://github.com/CyberRageAnonymous/eagle-os/releases).

GitHub limits a single asset to 2 GiB and the hybrid BIOS/UEFI ISO is
about 2.3-2.5 GiB, so the v1.0 ISO is published as split parts
(`eagle-os-1.0-amd64.hybrid.iso.part-00`, `.part-01`, ...), together with
`eagle-os-1.0-amd64.hybrid.iso.sha256`, `READ-ME-FIRST.txt`, and
`join-eagle-os.sh` / `join-eagle-os.bat` helper scripts. Read
`READ-ME-FIRST.txt`, join the parts in order, and verify the checksum
before writing the image:

```bash
cat eagle-os-1.0-amd64.hybrid.iso.part-* > eagle-os-1.0-amd64.hybrid.iso
sha256sum -c eagle-os-1.0-amd64.hybrid.iso.sha256
```

(On Windows, join every part in order with `copy /b ...` or
`join-eagle-os.bat`, then check with
`certutil -hashfile eagle-os-1.0-amd64.hybrid.iso SHA256`.)
If a future release is under 2 GiB, a single ISO plus its `.sha256` file
may be attached instead - always follow that release's
`READ-ME-FIRST.txt`.

Requirements: amd64 PC, BIOS or UEFI, Secure Boot **disabled** (the
custom kernel is unsigned and Secure Boot is not supported), 2 GB RAM
minimum (4 GB recommended), and an 8 GB or larger USB stick (a good
USB 3 stick is strongly recommended).

## Quick start

1. **Get the image.** Download the `.part-*` files and the `.sha256`
   file, join them (see above), and verify with
   `sha256sum -c eagle-os-1.0-amd64.hybrid.iso.sha256`.
2. **Write USB and boot.** Write the joined ISO to a USB stick in
   DD/image mode (balenaEtcher, Rufus in DD mode - not ISO mode - or
   `dd`), disable Secure Boot in firmware, and boot the stick. Choose
   **Try Eagle OS (live session)** to try it, or
   **Install Eagle OS on this computer** to start the installer on the
   text console before the live desktop appears. The live login is
   `user` / `live`, with passwordless sudo in the live session only;
   live changes are not persistent.
3. **Install.** The boot-menu installer starts with the user account and
   hostname, then asks for the disk: back up first - the installer is
   destructive. It offers whole-disk erase or an existing partition,
   BIOS or UEFI boot, installs GRUB, and removes the live passwordless
   sudo and autologin. You can also open **Install Eagle OS** from the
   live desktop. Remove the USB stick when prompted to reboot.

Full instructions: [Usage guide](docs/USAGE.md),
[Troubleshooting](docs/TROUBLESHOOTING.md).

## Features

| Area | What is included |
| --- | --- |
| Base | Debian 13 (trixie), amd64, `main contrib non-free non-free-firmware`, XFCE desktop, Firefox ESR, Kali-style QTerminal (Kali-Dark, Fira Code, two-line prompt) |
| Kernel | Custom Linux 6.12.121-eagle (6.12.y series, Debian-derived config plus fragment); x86-64 baseline ISA for the kernel, decompressor and UEFI EFI stub, plus built-in USB/HID/PS/2/I2C input, enforced at build time |
| Installer | Guided terminal installer: starts before the live desktop from the boot menu, user account and hostname first, whole-disk or existing-partition, UEFI or BIOS GRUB, `ext4`/`btrfs`, live-state cleanup |
| Everyday tools | Root Terminal, PowerShell 7, Notepad/Mousepad, Firefox ESR, Thunar, Galculator and the Xfce utilities |
| Security tools | Broad Debian trixie pentest/forensics toolkit (recon, web, wireless, passwords, forensics, reverse engineering, anonymity) plus `metasploit-framework` from a strictly pinned Kali source; all tools are grouped under **Applications > Eagle Security**, with Wireshark, Zenmap, Gufw and ClamTK included as graphical front ends. PowerShell 7 is installed from the same pinned source and uses Debian's ICU 76 |
| Low RAM | zram compressed swap, a single `earlyoom` policy (systemd-oomd masked), TLP, small volatile journal, socket-activated CUPS, trimmed boot services and bounded stop timeouts; usable at 2 GB, better at 4 GB |
| Hardware | Broad Xorg drivers, Wi-Fi/GPU firmware, WWAN modem tools, NVMe/SMART tools, extra filesystems |
| Boot | One hybrid ISO: isolinux (BIOS) and GRUB (UEFI) with the same top-level menu - Try live, Install, safe graphics, Utilities (BIOS: HDT, medium check, local boot; UEFI: firmware settings, medium check); Plymouth splash |
| Identity | Branded os-release/motd, six wallpapers (default: cobalt "cobalt-halo"), GRUB/Plymouth themes, `eagle-info` |

## Security posture

- The installed system has a locked root account; administration is via
  your own account in the `sudo` group. Live passwordless sudo and
  autologin are removed by the installer.
- AppArmor profiles are loaded and UFW is enabled with a default-deny
  incoming policy (`sudo ufw status verbose`, `sudo aa-status`).
  Hardened sysctl defaults ship in the image.
- No SSH server is installed, so no remote-login service listens by
  default.
- The custom kernel is unsigned: Secure Boot must remain disabled, and
  downloads are verified by SHA-256 checksum only (no release signing
  yet in v1.0).

## Documentation

- [Usage guide](docs/USAGE.md) - download, USB, live session,
  installation, first boot, updates, recovery
- [Troubleshooting](docs/TROUBLESHOOTING.md) - boot, graphics, VM mouse,
  Wi-Fi firmware, installer, checksum, and low-RAM problems
- [Release notes](docs/RELEASE_NOTES.md) - 1.0 "Genesis" highlights and
  known limitations
- [Security tools](docs/SECURITY_TOOLS.md) - toolkit contents and
  repository policy
- [Architecture](docs/ARCHITECTURE.md) - boot flow, kernel packaging,
  and build design
- [Build guide](docs/BUILD.md) - build from source, CI, branding, and
  kernel configuration

## Build from source

See the [Build guide](docs/BUILD.md). In short: build the kernel, then
the ISO, then smoke-test it in QEMU:

```bash
bash scripts/lint.sh
./scripts/build-kernel.sh
./scripts/docker-build.sh
bash scripts/smoke-test.sh
```

or use the Makefile: `make lint`, `make kernel`, `make docker-iso`,
`make iso`, `make smoke` (`make help` lists them). On GitHub, dispatch
the build workflow with
`gh workflow run build.yml -f target=all`, or push a `v*` tag to publish
a release.

## License

Project code is MIT licensed (see [LICENSE](LICENSE), Copyright (c) 2026
Eagle OS Project). The Linux kernel is GPL-2.0; Debian packages carry
their own licenses under `/usr/share/doc/<package>/copyright`.
