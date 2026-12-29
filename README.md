# Eagle OS 1.0.2 "Genesis"

**Built to fly.**

Eagle OS 1.0.2 "Genesis" is an install-only, fully English XFCE system
based on Debian 13 (trixie), with a custom `6.12.121-eagle` kernel, a
guided terminal installer, and a broad penetration-testing and forensics
toolkit. It targets modest hardware: 2 GB of RAM is usable, 4 GB is
recommended.

The ISO does not boot a live desktop. Its first boot screen is a plain
text GRUB menu, visible for 10 seconds on a fresh boot, with **Install
Eagle OS** as the default entry; if you do nothing, the installer starts
automatically. There are no live-session entries and no "Try Eagle OS"
entry. The boot medium only runs the text (whiptail) installer: the live
account is locked and LightDM is disabled there. When an Eagle OS
installation already exists, the GRUB boot menu on both BIOS and UEFI
defaults to **Boot installed Eagle OS** and starts it automatically
after a 2-second hidden delay; holding Esc during those 2 seconds shows the text menu so you can
choose **Install Eagle OS** to reinstall. The installer also warns before
touching an existing install.

The installer detects whether it runs in a virtual machine (VirtualBox,
VMware, QEMU/KVM, Hyper-V, Xen) or on physical hardware and shows that
environment, the boot medium, and the selected disk identity on the
welcome, target-disk, confirmation, and summary screens. A VM is only
offered disks attached to that VM; a physical disk passed through to the
VM appears there too and is treated as a normal target.

The default wallpaper is the cobalt "cobalt-halo" artwork (six supplied
wallpapers plus the generated `eagle-wallpaper.png` default alias ship
with the image); the installed system's Plymouth boot splash and desktop
use the same identity. The GRUB menu is text-only, with no graphical
theme. See `config/branding/` in the repository for the artwork sources.

[![Build Eagle OS](https://github.com/CyberRageAnonymous/eagle-os/actions/workflows/build.yml/badge.svg)](https://github.com/CyberRageAnonymous/eagle-os/actions/workflows/build.yml)

## Download

The hybrid BIOS/UEFI ISO is well over 2 GiB, past GitHub's 2 GiB
release-asset limit, so it is **not** published as a GitHub Release
asset and there is no release page for it. Every successful build
publishes the image as a GitHub Actions artifact from the "Build Eagle
OS" workflow:

1. Open the
   [Build Eagle OS workflow](https://github.com/CyberRageAnonymous/eagle-os/actions/workflows/build.yml).
2. Select the newest successful run and download the `iso` artifact from
   the workflow run page's Artifacts section. It is a zip containing
   `eagle-os-1.0.2-amd64.hybrid.iso` and its `.sha256` file, and is
   retained for 30 days.
3. Verify the checksum before writing the image:

   ```bash
   sha256sum -c eagle-os-1.0.2-amd64.hybrid.iso.sha256
   ```

With the GitHub CLI:

```bash
gh run list -R CyberRageAnonymous/eagle-os --workflow build.yml --limit 5
gh run download <run-id> -R CyberRageAnonymous/eagle-os -n iso
```

The website source lives on the `website` branch. Test builds are not
published automatically: the repository owner runs the
**Publish approved build** workflow with the chosen run ID and approves
the protected `release` environment, which updates the site's
`data/latest.json` manifest. The site's download button links to that
approved `iso` artifact (or an external URL supplied at approval time).

Requirements: amd64 PC, BIOS or UEFI, Secure Boot **disabled** (the
custom kernel is unsigned and Secure Boot is not supported), 2 GB RAM
minimum (4 GB recommended), an 8 GB or larger USB stick (a good USB 3
stick is strongly recommended), and a disk of at least 16 GiB (20 GiB
or more recommended) for the expanded toolkit and desktop.

## Quick start

1. **Get the image.** Download the `iso` artifact (see above) and verify
   the ISO with
   `sha256sum -c eagle-os-1.0.2-amd64.hybrid.iso.sha256`.
2. **Write USB and boot.** Write the ISO to a USB stick in DD/image mode
   (balenaEtcher, Rufus in DD mode - not ISO mode - or `dd`), disable
   Secure Boot in firmware, and boot the stick. The first boot screen is
   a plain text GRUB menu on both BIOS and UEFI, visible for 10 seconds
   on a fresh boot, with **Install Eagle OS** as the default entry. Press
   Enter to start immediately, or do nothing and the installer starts
   automatically. There is no live desktop or live login to try first.
3. **Install.** Follow the Kali-like installer prompts: Welcome,
   Language, keyboard layout, time zone, hostname, domain, user account,
   backup confirmation, target disk, installation mode, EFI system
   partition handling on UEFI, filesystem, and an installation summary
   to confirm. Every question before the disk is written has a **Back**
   control that returns to the previous question with your answers kept;
   **Exit installer** on the first Welcome screen cancels and powers off.
   The installer shows whether it detected a virtual machine or physical
   hardware. Back up first - the installer is destructive. For whole-disk
   mode you must type the exact device path to confirm the erase. When
   installation completes, the completion screen shows **Power off
   (recommended)**, **Reboot now**, and **Show boot instructions**.
   Detaching the installation medium (on a VM, the virtual ISO/CD-ROM) is
   still recommended; if you choose **Reboot now** with the ISO still
   attached, the boot menu finds the installed system and starts it
   automatically after a 2-second hidden delay (hold Esc during those
   2 seconds to show the text menu).

Cancelling from the first Welcome screen, or choosing **No** at the
existing-installation warning, shows "Installation cancelled" and powers
the machine off; there is no desktop to fall back to. A failed
installation shows the log at
`/var/log/eagle-installer.log` (also copied to the target when it is
mounted), unmounts the target, and powers off, so the machine does not
boot straight back into the installer. Start it again to retry.

Full instructions: [Usage guide](docs/USAGE.md),
[Troubleshooting](docs/TROUBLESHOOTING.md).

## Boot menu

The first boot screen is the same plain text GRUB menu on BIOS and UEFI.
It uses the console only: no graphical theme, splash image, font loading,
video driver probing or PC-speaker beep. **Install Eagle OS** is the
default entry on a fresh boot, so leaving the machine alone starts the
installer automatically after the 10-second menu. There are no
live-session entries, no "Try Eagle OS" entry, and no "safe graphics"
entry.

Once an Eagle OS installation exists (a root filesystem labelled
`eagle-root` containing `/etc/eagle-os/installed`, written by the
installer after GRUB is installed), GRUB searches for that marker on
both firmware paths. When it is found, **Boot installed Eagle OS**
becomes the default and the menu is hidden: a reboot with the ISO still
attached starts the installed system automatically after a 2-second
hidden delay. Holding Esc during those 2 seconds shows the text menu so
you can choose **Install Eagle OS** to reinstall. **Install Eagle OS**
remains selectable; if an existing installation is found, the installer
warns and asks before reinstalling.

| Firmware | Entry |
| --- | --- |
| BIOS and UEFI (GRUB) | **Install Eagle OS** (default on a fresh boot with a visible 10-second menu; boots the installer with `eagle.installer=1`) |
| BIOS and UEFI (GRUB) | **Boot installed Eagle OS** (`id=eagle-installed`; loads the installed disk's GRUB configuration; default with a 2-second hidden delay when `/etc/eagle-os/installed` is found) |

The installed system uses the same text console menu, hidden for 2 seconds
on a normal boot. Its fallback menu contains only Eagle OS (and its
Advanced options); there is no firmware-setup shortcut and no recovery
entry. For a rescue shell, hold Esc (or Shift) during the first 2 seconds
of boot, press `e` on the Eagle OS entry and append
`systemd.unit=rescue.target` (or `single`) to the `linux` line.

## Installer at a glance

The installer runs directly from the boot medium as a text (whiptail)
program; every question before the disk is written has a **Back** control
that returns to the previous question with your answers kept, while
**Exit installer** on the first Welcome screen cancels and powers off.
The order is:

1. Welcome, with the detected environment (virtual machine or physical
   machine) and boot medium
2. Language (English)
3. Keyboard layout (`us`, `gb`, `de`, `fr`, `es`, `it`, `ru`, `tr`, `ir`)
4. Time zone (UTC, Asia/Tehran, Europe/London, Europe/Berlin,
   Europe/Paris, Europe/Madrid, Europe/Rome, Europe/Moscow,
   Europe/Istanbul, America/New_York, America/Chicago, America/Denver,
   America/Los_Angeles, Asia/Tokyo, Australia/Sydney)
5. Hostname
6. Domain (optional; leave blank for none)
7. User account: username, full name, and password
8. Backup confirmation
9. Target disk, showing the detected environment and disk size/model; a
   VM lists only disks attached to that VM, and an existing Eagle OS
   installation is called out
10. Installation mode: "Guided - use the entire disk" (erase) or
    "Manual - use an existing partition"
11. ESP handling on UEFI machines
12. Filesystem choice (`ext4` or `btrfs`)
13. Installation summary - detected environment, boot medium, language,
    keyboard, time zone, hostname, domain, user, root login locked (use
    sudo), disk, mode, filesystem, and boot mode - then confirmation.
    For whole-disk mode, type the device path to confirm the erase.
14. Progress, then a completion screen offering **Power off
    (recommended)**, **Reboot now**, and **Show boot instructions**
    (per-hypervisor ISO detach steps for VirtualBox, VMware, QEMU /
    virt-manager, and Hyper-V). The installer also records an
    `/etc/eagle-os/installed` marker on the target and, on UEFI, moves
    the `Eagle OS` NVRAM entry to the front of `BootOrder` when the
    firmware allows it.

Passwords must be at least 8 characters and at most 128 characters,
with no forced character classes; the password must not contain or
equal the username. It is written directly to the target, bypassing
the target's PAM complexity settings.

The installer applies your language/locale, keyboard layout, time zone,
and hostname/domain choices to the installed system, creates your user
(with the full name you entered) and adds it to the `sudo` group, and
removes live-only artifacts from the installed system (the live
account, autologin, the live sudo rule, installer launchers/services,
machine-id, and live-boot configs).

## Features

| Area | What is included |
| --- | --- |
| Base | Debian 13 (trixie), amd64, `main contrib non-free non-free-firmware`, XFCE desktop, Firefox ESR, Kali-style QTerminal (Kali-Dark, Fira Code, two-line prompt) |
| Kernel | Custom Linux 6.12.121-eagle (6.12.y series, Debian-derived config plus fragment); x86-64 baseline ISA for the kernel, decompressor and UEFI EFI stub, plus built-in USB/HID/PS/2/I2C input and common SATA/PATA/SCSI/NVMe/CD-ROM storage, enforced at build time. Full preemption (dynamically switchable), THP madvise, zstd-compressed modules, and debug/server overhead trimmed |
| Installer | Guided text (whiptail) wizard that runs directly from the boot medium - no live desktop: language, keyboard, time zone, hostname/domain, and user account prompts first, backup confirmation, whole-disk erase ("Guided") or existing-partition ("Manual") mode, UEFI ESP handling, BIOS or UEFI GRUB, `ext4`/`btrfs`, installation summary before anything is written, reversible **Back** navigation on pre-destructive steps, and live-state cleanup |
| Everyday tools | Root Terminal, PowerShell 7, Notepad/Mousepad, Firefox ESR, Thunar, Galculator and the Xfce utilities |
| Security tools | 594-package pentest/forensics toolkit (144 core plus a 450-package extended set: 385 in 1.0 plus 65 added in 1.0.1, covering recon/DNS/IPv6, web, VoIP, wireless, passwords, exploitation, forensics, reverse engineering, hardware/embedded/NFC/mobile/SDR, anonymity, and host hardening). All are Debian trixie packages except `metasploit-framework`, which comes from a strictly pinned Kali source. 149 curated launchers sit under **Applications > Eagle Security** (including a new Hardware and Embedded submenu, Wireshark, Zenmap, Gufw and ClamTK as graphical front ends, plus a Metasploit terminal launcher); the remaining CLI tools run from any terminal. Optional security daemons, including USBGuard, ship installed but disabled at boot. PowerShell 7 comes from the same pinned source and uses Debian's ICU 76 |
| Low RAM | zram compressed swap, a single `earlyoom` policy (systemd-oomd masked), TLP, small volatile journal, socket-activated CUPS, trimmed boot services and bounded stop timeouts, a minimal zstd live/installer initramfs without bundled GPU/network firmware, zstd-level-19 squashfs by default, and performance sysctl overrides that keep browser sandboxes and profiling tools usable; usable at 2 GB, better at 4 GB |
| Hardware | Broad Xorg drivers, Wi-Fi/GPU firmware, WWAN modem tools, NVMe/SMART tools, extra filesystems |
| Boot | One hybrid install-only ISO with the same plain text GRUB menu on BIOS and UEFI: on a fresh boot the menu is visible for 10 seconds with **Install Eagle OS** as the default (no live or safe-graphics entries); once an installation is detected, **Boot installed Eagle OS** is the default and starts automatically after a 2-second hidden delay (hold Esc to show the menu). Installer boots straight to the local text console (Plymouth off on the boot medium); the installed system boots automatically with a hidden 2-second text menu and keeps the branded Plymouth splash |
| Identity | Branded os-release/motd, six wallpapers (default: cobalt "cobalt-halo"), Plymouth splash theme, `eagle-info` |

## Security posture

- The installed system has a locked root account; administration uses
  the password of the account you created during installation via
  `sudo` (password required, no NOPASSWD). The **Root Terminal** on the
  installed desktop runs `sudo -k -i` and likewise prompts for your
  user's password. On the boot medium there is no login at all: the
  live account is locked, LightDM is disabled, and the medium only runs
  the installer - the installer removes live-only artifacts (the live
  account, autologin, and the live sudo rule) from the installed system.
- AppArmor profiles are loaded and UFW is enabled with a default-deny
  incoming policy (`sudo ufw status verbose`, `sudo aa-status`).
  Hardened sysctl defaults ship in the image, with performance overrides that keep browser sandboxes and profiling tools usable.
- No SSH server is installed, so no remote-login service listens by
  default.
- The custom kernel is unsigned: Secure Boot is not supported, so boot
  with Secure Boot disabled (or in Setup Mode/CSM as appropriate for
  your firmware) and keep it that way on the installed system. Downloads
  are verified by SHA-256 checksum only (no release signing yet in v1.0.2).

## Documentation

- [Usage guide](docs/USAGE.md) - download, USB writing, boot menu,
  installation, first boot on the installed system, updates, recovery
- [Troubleshooting](docs/TROUBLESHOOTING.md) - boot, graphics, VM mouse,
  Wi-Fi firmware, installer, checksum, and low-RAM problems
- [Release notes](docs/RELEASE_NOTES_1.0.2.md) - 1.0.2 "Genesis"
  performance and low-RAM highlights (see also the historical
  [1.0.1 release notes](docs/RELEASE_NOTES_1.0.1.md) and
  [1.0 release notes](docs/RELEASE_NOTES.md))
- [Security tools](docs/SECURITY_TOOLS.md) - toolkit contents and
  repository policy
- [Architecture](docs/ARCHITECTURE.md) - boot flow, kernel packaging,
  and build design
- [Build guide](docs/BUILD.md) - build from source, CI, branding, and
  kernel configuration

## Build from source

See the [Build guide](docs/BUILD.md). Build the kernel, then the ISO,
then smoke-test it in QEMU:

```bash
bash scripts/lint.sh
./scripts/build-kernel.sh
./scripts/docker-build.sh
bash scripts/smoke-test.sh
```

or use the Makefile: `make lint`, `make kernel`, `make docker-iso`,
`make iso`, `make smoke` (`make help` lists them). On GitHub, dispatch
the build workflow with
`gh workflow run build.yml -f target=all`, or push a `v*` tag to trigger
a build. The ISO is published as the `iso` artifact, not a release.

## License

Project code is MIT licensed (see [LICENSE](LICENSE), Copyright (c) 2026
Eagle OS Project). The Linux kernel is GPL-2.0; Debian packages carry
their own licenses under `/usr/share/doc/<package>/copyright`.
