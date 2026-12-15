# Eagle OS 1.0 "Genesis" - release notes

Built to fly.

Eagle OS 1.0 "Genesis" is the first release of a Debian 13 (trixie),
amd64, XFCE live and installable system with a custom kernel, a guided
terminal installer, and a broad security toolkit. It targets machines
with as little as 2 GB of RAM (4 GB recommended).

## Highlights

- **Branding.** A single identity across `/etc/os-release`,
  `/etc/lsb-release`, motd/issue, the hostname `eagle-os`, the Plymouth
  splash, the GRUB theme, the desktop wallpaper, and the `eagle-info`
  summary tool. English is the default locale (`en_US.UTF-8`, US
  keyboard, UTC). Six supplied wallpapers plus the generated default
  alias ship in `/usr/share/backgrounds/eagle/`; the default
  (`eagle-wallpaper.png`) is the cobalt "cobalt-halo" artwork,
  centre-cropped to 1920x1080.
- **Custom kernel with input/USB fix.** Linux 6.12.121-eagle, built from
  kernel.org sources with a Debian-derived configuration plus
  `config/kernel/fragment.config`. The build enforces the x86-64
  baseline instruction set (`-march=x86-64 -mtune=generic`) for the
  kernel, its compressed boot stub and the UEFI EFI stub, selects
  `DEBUG_INFO_NONE`, and disassembles the compiled early-boot objects,
  failing if any BMI/ADX instruction remains. It also verifies at build
  time that USB host controllers, USB HID, PS/2 mouse and touchpad
  drivers, and I2C HID are built in - a kernel that cannot see a
  keyboard, mouse, touchpad, or the live USB stick itself must fail the
  build rather than ship.
- **XFCE polish.** XFCE 4 with LightDM, Arc Dark / Papirus Dark,
  PipeWire, Firefox ESR, a preconfigured 28-pixel panel with the Whisker
  menu, symbolic tray icons, Super-key shortcuts, and a Kali-style
  terminal: QTerminal with the Kali-Dark palette, Fira Code, and Kali's
  two-line prompt. Root Terminal, PowerShell 7 and Notepad are one click
  away. Qt applications such as Wireshark follow the GTK theme, and
  Firefox ships with conservative defaults for 2 GB machines (no
  telemetry, no sponsored tiles, reduced animation). The boot menu offers
  a safe-graphics entry for machines whose graphics hardware needs
  fallback modesetting.
- **Security menu.** The toolkit is no longer terminal-only: every tool
  has a launcher under **Applications > Eagle Security**, grouped into
  Recon and Scanning, Web and Exploitation, Passwords, Wireless,
  Sniffing and MITM, Forensics, Reverse Engineering, Anonymity and
  Tunnels, and Firewall and Hardening. CLI entries open a terminal with
  the tool's help text and a ready shell; graphical tools (Wireshark,
  Zenmap, Gufw, ClamTK, Metasploit) start directly.
- **Boot menu.** BIOS (isolinux) and UEFI (GRUB) menus offer the same
  top-level entries with a 10-second timeout: **Try Eagle OS (live
  session)** (default), **Install Eagle OS on this computer** (starts
  the installer on the text console before the live desktop), **Try
  Eagle OS (safe graphics)**, and **Utilities** (medium verification on
  both; Hardware Detection Tool and boot-from-first-hard-disk on BIOS,
  UEFI Firmware Settings on UEFI).
- **Installer.** A guided terminal installer (`eagle-installer`, also
  available as the desktop icon **Install Eagle OS** in a Try session)
  supporting whole-disk erase or an existing partition as `/`, for
  either UEFI or BIOS boot. The boot-menu entry runs it on tty1 before
  LightDM starts; it asks for the user account and hostname first, then
  the disk. It refuses to install onto the disk holding the live medium,
  requires backup confirmation and (in erase mode) typing the exact
  device path, writes `/etc/fstab` by UUID, installs GRUB, and removes
  the live account's passwordless sudo and autologin. The root password
  is locked; the user you create is the only login.
- **Security toolkit.** A broad, Debian-based penetration-testing and
  forensics collection covering reconnaissance, web testing, sniffing,
  wireless, password attacks, exploitation, forensics, reverse
  engineering, anonymity, and hardware/RF tools, plus
  `metasploit-framework` from a strictly pinned Kali source (Kali
  packages are pinned below Debian so only explicitly requested packages
  are installed from Kali). PowerShell 7 is the Kali build; its ICU
  requirement is met by Debian's `libicu76`, and no Kali repository
  remains in the image. See [SECURITY_TOOLS.md](SECURITY_TOOLS.md).
- **Hardening.** Locked root account, AppArmor profiles loaded, UFW
  firewall enabled with a default-deny incoming policy (check with
  `sudo ufw status verbose` and `sudo aa-status`), tuned sysctl
  defaults, no SSH server installed, and no passwordless sudo or
  autologin on the installed system.
- **Low-RAM design.** Compressed zram swap (zstd, 50% of RAM), one
  `earlyoom` out-of-memory policy (systemd-oomd is masked so it cannot
  kill whole desktop cgroups), a small volatile journal, TLP power
  tuning, socket-activated CUPS, and trimmed boot services keep the live
  session usable on 2 GB. Bounded systemd stop timeouts prevent a single
  wedged service from holding shutdown for minutes. Broad Xorg drivers,
  Wi-Fi/GPU firmware, and extra filesystems widen laptop support.

## Installation

1. Download the release assets from
   https://github.com/CyberRageAnonymous/eagle-os/releases - the ISO
   parts (`eagle-os-1.0-amd64.hybrid.iso.part-00`, `.part-01`, ...),
   `eagle-os-1.0-amd64.hybrid.iso.sha256`, `READ-ME-FIRST.txt`, and the
   `join-eagle-os.sh` / `join-eagle-os.bat` helper for your platform.
   (GitHub limits a single asset to 2 GiB and the ISO is larger, so the
   ISO is published as split parts; follow `READ-ME-FIRST.txt`.)
2. Join the parts in order, then verify:
   `sha256sum -c eagle-os-1.0-amd64.hybrid.iso.sha256`
   (Windows: `certutil -hashfile eagle-os-1.0-amd64.hybrid.iso SHA256`,
   compared with the published hash).
3. Write the joined ISO to a USB stick (8 GB or larger) in DD/image
   mode: balenaEtcher, Rufus in DD mode (not ISO mode), or `dd`.
4. Disable Secure Boot in firmware - it is not supported, because the
   custom kernel is unsigned - then boot the stick and choose
   **Try Eagle OS (live session)**, or
   **Install Eagle OS on this computer** to start the installer on the
   text console before the live desktop.
5. In install mode, create the user account and hostname first, then
   choose the disk. In Try mode the live session logs in automatically;
   if you log out or lock the screen, sign back in as `user` with
   password `live`. Start **Install Eagle OS** from the desktop when you
   are ready.

Full walkthrough: [USAGE.md](USAGE.md).

## Checksums

SHA-256 for the joined ISO: see the attached
`eagle-os-1.0-amd64.hybrid.iso.sha256` asset for this release.

The `.sha256` asset is generated when the release image is built and is
also written into `READ-ME-FIRST.txt`. Always verify with
`sha256sum -c eagle-os-1.0-amd64.hybrid.iso.sha256` (or
`certutil -hashfile ... SHA256` on Windows) before writing the image; the
check must pass before the stick is written.

## Known limitations

- **Secure Boot is unsupported.** The custom kernel is unsigned;
  firmware with Secure Boot enabled will reject it. Disable Secure Boot
  in firmware settings.
- **No release signing yet.** Downloads are verified with the published
  SHA-256 checksum only; there is no signed release or signed kernel in
  this version.
- **Low-RAM guidance.** 2 GB RAM is usable for the live session and the
  installed desktop, but 4 GB is recommended. The live system runs from
  the USB stick, so a slow stick makes a 2 GB machine feel slower; use a
  good USB 3 stick. In virtual machines use at least 2 GB RAM and
  2 vCPUs, and enable a USB tablet (absolute pointing) device if the
  mouse seems stuck.
- **No persistence in the live session.** Changes made while running
  from USB are lost on reboot. Install to disk to keep them.
- **Manual updates.** Automatic apt timers are disabled in the image;
  run `sudo apt update && sudo apt upgrade` on the installed system.
  Archive kernel updates do not replace the custom `-eagle` kernel.
- **Installer scope.** The installer is a guided terminal tool, not a
  graphical dual-boot installer. Whole-disk mode erases the selected
  disk; installing alongside another system is at your own risk.
- **amd64 only, BIOS or UEFI.** No other architectures are built.

## Upgrade and installation note

There is no in-place upgrade path from a live session: live changes are
not persistent, so "upgrading" a running live system means installing
to disk. On an already installed Eagle OS system, use
`sudo apt update && sudo apt upgrade` for package updates; a future
Eagle OS release with a new custom kernel is a fresh installation
(back up your data first), not an apt upgrade. NVIDIA proprietary
drivers are not bundled; the open drivers and Mesa are included, and
Secure Boot must stay disabled for third-party kernel modules.

Source: https://github.com/CyberRageAnonymous/eagle-os - build
instructions in [BUILD.md](BUILD.md).
