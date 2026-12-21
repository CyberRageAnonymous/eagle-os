# Eagle OS 1.0 "Genesis" - release notes

Built to fly.

Eagle OS 1.0 "Genesis" is the first release of a Debian 13 (trixie),
amd64, XFCE install-only system with a custom kernel, a guided terminal
installer, and a broad security toolkit. Like Kali Linux's installer image,
the USB stick always installs to a disk: there is no live session and no
"try before install" mode. It targets machines with as little as 2 GB of
RAM (4 GB recommended).

## Highlights

- **Branding.** A single identity across `/etc/os-release`,
  `/etc/lsb-release`, motd/issue, the hostname `eagle-os`, the Plymouth
  splash, the desktop wallpaper, and the `eagle-info` summary tool. The
  GRUB menu is text-only with no graphical theme. English is the default
  locale (`en_US.UTF-8`, US keyboard, UTC). Six supplied wallpapers plus
  the generated default alias ship in `/usr/share/backgrounds/eagle/`;
  the default (`eagle-wallpaper.png`) is the cobalt "cobalt-halo"
  artwork, centre-cropped to 1920x1080.
- **Custom kernel with input/USB fix.** Linux 6.12.121-eagle, built from
  kernel.org sources with a Debian-derived configuration plus
  `config/kernel/fragment.config`. The build enforces the x86-64
  baseline instruction set (`-march=x86-64 -mtune=generic`) for the
  kernel, its compressed boot stub and the UEFI EFI stub, selects
  `DEBUG_INFO_NONE`, and disassembles the compiled early-boot objects,
  failing if any BMI/ADX instruction remains. It also verifies at build
  time that USB host controllers, USB HID, PS/2 mouse and touchpad
  drivers, and I2C HID are built in - a kernel that cannot see a
  keyboard, mouse, touchpad, or the boot USB stick itself must fail the
  build rather than ship.
- **XFCE polish.** XFCE 4 with LightDM, Arc Dark / Papirus Dark,
  PipeWire, Firefox ESR, a preconfigured 28-pixel panel with the Whisker
  menu, symbolic tray icons, Super-key shortcuts, and a Kali-style
  terminal: QTerminal with the Kali-Dark palette, Fira Code, and Kali's
  two-line prompt. Root Terminal, PowerShell 7 and Notepad are one click
  away. Qt applications such as Wireshark follow the GTK theme, and
  Firefox ships with conservative defaults for 2 GB machines (no
  telemetry, no sponsored tiles, reduced animation). The desktop is
  copied to the target by the installer; the boot medium itself never
  starts it.
- **Security menu.** The toolkit has 99 curated launchers under
  **Applications > Eagle Security**, grouped into Recon and Scanning, Web
  and Exploitation, Passwords, Wireless, Sniffing and MITM, Forensics,
  Reverse Engineering, Anonymity and Tunnels, and Firewall and Hardening.
  CLI entries open a terminal with the tool's help text and a ready shell;
  graphical tools (Wireshark, Zenmap, Gufw, ClamTK and others) start
  directly, and Metasploit opens a terminal running `msfconsole`. The
  remaining command-line packages in the 529-entry toolkit run from any
  terminal without a dedicated launcher.
- **Boot menu.** BIOS and UEFI boot the same plain text GRUB menu (console
  only, no graphical theme). On a fresh boot the menu is visible for 10
  seconds and **Install Eagle OS** is the default. **Boot installed Eagle
  OS** searches for the installed-system marker; when found it becomes
  the default and the menu is hidden, so a reboot with the ISO still
  attached starts the installed system automatically after a 2-second
  delay on both BIOS and UEFI. Hold Esc during those 2 seconds to show
  the text menu. There is no live-session, safe-graphics or extra utility
  entry. On the install medium Plymouth is disabled and the local VGA
  console is preferred, with tty1 activated explicitly and console
  blanking off, so selecting the installer goes straight to the text
  wizard. The installed system boots automatically with a hidden 2-second
  text menu and keeps the branded Plymouth splash. Its fallback menu
  contains only Eagle OS (and its Advanced options) with no firmware-setup
  shortcut; with recovery entries disabled, hold Esc (or Shift) during the
  first 2 seconds, press `e` on the Eagle OS entry and append
  `systemd.unit=rescue.target` (or `single`) for a rescue shell.
- **Installer.** A guided terminal installer (`eagle-installer`) that runs
  on tty1 before any display manager, asking first for language (English),
  keyboard layout, time zone, hostname/domain and your user account, then
  for the target disk - the same order as Kali. It detects whether it is
  running in a virtual machine or on physical hardware, shows that along
  with the boot medium and target disk identity, and warns before
  overwriting an existing Eagle OS installation. It supports whole-disk
  erase or an existing partition as `/`, for either UEFI or BIOS boot. It
  refuses to install onto the disk holding the boot medium, requires backup
  confirmation and (in erase mode) typing the exact device path, writes
  `/etc/fstab` by UUID, installs GRUB (with a removable UEFI fallback,
  an NVRAM entry created for this install and `BootOrder` promotion when
  firmware allows), writes an
  `/etc/eagle-os/installed` marker on the target, and removes the locked
  live account, its defence-in-depth sudo rule and any autologin. The root
  password is locked; the user you create is the only login. Every question
  before the disk is written has a **Back** control that returns to the
  previous question with answers kept (some security-sensitive fields are
  deliberately not pre-filled); **Back** on the first Welcome screen exits
  the installer, and cancelling or a failure powers the machine off,
  because there is no live desktop to fall back to. The completion screen
  offers **Power off (recommended)**, **Reboot now**, and per-VM boot
  instructions.
- **Account safety.** The boot medium creates a live account only so
  live-config can run; it is locked immediately, LightDM is disabled on the
  medium, and there is no autologin. The installed system shows the LightDM
  greeter, locks root, and gives your user password-based sudo. The
  password policy is deliberately usable, matching Kali: at least 8
  characters, no required character classes, no dictionary check, and the
  username is rejected.
- **Security toolkit.** A 529-entry, Debian-based penetration-testing and
  forensics collection (144 core plus a 385-package extended set):
  reconnaissance, scanning and network analysis; SMB/LDAP/Active
  Directory; web testing and exploitation; packet capture and TLS
  interception; wireless, RF and SDR; password attacks, hashing and
  cryptanalysis; forensics, anti-malware and incident response; reverse
  engineering, debugging and fuzzing; anonymity, tunnels, proxies and
  VPNs; hardware, embedded and smartcard security; and host hardening and
  network defence. All are Debian trixie packages except
  `metasploit-framework`, which comes from a strictly pinned Kali source
  (Kali packages are pinned below Debian so only explicitly requested
  packages are installed from Kali). PowerShell 7 is the Kali build; its
  ICU requirement is met by Debian's `libicu76`, and no Kali repository
  remains in the image. Optional security daemons ship installed but
  disabled at boot so they do not consume RAM, open ports or bypass the
  UFW baseline; start what you need on demand. 99 launchers cover common
  workflows and the rest are available from the terminal. See
  [SECURITY_TOOLS.md](SECURITY_TOOLS.md).
- **Hardening.** Locked root account, AppArmor profiles loaded, UFW
  firewall enabled with a default-deny incoming policy (check with
  `sudo ufw status verbose` and `sudo aa-status`), tuned sysctl
  defaults, no SSH server installed, no live login (locked account,
  LightDM disabled on the medium), and no passwordless sudo or
  autologin on the installed system.
- **Low-RAM design.** Compressed zram swap (zstd, 50% of RAM), one
  `earlyoom` out-of-memory policy (systemd-oomd is masked so it cannot
  kill whole desktop cgroups), a small volatile journal, TLP power
  tuning, socket-activated CUPS, trimmed boot services, and optional
  security daemons disabled at boot keep the installer and the installed
  desktop usable on 2 GB. Bounded systemd stop timeouts prevent a single
  wedged service from holding shutdown for minutes. Broad Xorg drivers,
  Wi-Fi/GPU firmware, and extra filesystems widen laptop support.

## Installation

1. Download the `iso` artifact from the newest successful
   [Build Eagle OS run](https://github.com/CyberRageAnonymous/eagle-os/actions/workflows/build.yml),
   or use the link published on the website after the build is
   approved with the **Publish approved build** workflow. The artifact
   contains `eagle-os-1.0-amd64.hybrid.iso` and its `.sha256` file.
   GitHub Releases are not used because the ISO exceeds the 2 GiB
   release-asset limit; the artifact is retained for 30 days.
2. Verify:
   `sha256sum -c eagle-os-1.0-amd64.hybrid.iso.sha256`
   (Windows: `certutil -hashfile eagle-os-1.0-amd64.hybrid.iso SHA256`,
   compared with the value in the `.sha256` file).
3. Write the ISO to a USB stick (8 GB or larger) in DD/image mode:
   balenaEtcher, Rufus in DD mode (not ISO mode), or `dd`.
4. Disable Secure Boot in firmware - it is not supported, because the
   custom kernel is unsigned - then boot the stick. On a fresh boot the
   plain text menu stays visible for 10 seconds and **Install Eagle OS**
   is the default entry; choose it. If an installation is already found,
   it boots automatically after a 2-second hidden delay - hold Esc during
   those 2 seconds to show the menu and choose **Install Eagle OS** to
   reinstall instead.
5. The installer asks for language, keyboard layout, time zone,
   hostname/domain and your user account first, then the target disk.
   It shows whether it detected a virtual machine or physical hardware.
   There is no live session: the USB stick always installs to a disk.
   When installation finishes, detach the USB stick or virtual ISO and
   start the machine again; on a VM, power off (the default) before
   detaching the ISO. Cancelling a question or a failure powers the
   machine off.

Full walkthrough: [USAGE.md](USAGE.md).

## Checksums

SHA-256 for the ISO: see `eagle-os-1.0-amd64.hybrid.iso.sha256` in the
same `iso` artifact.

The `.sha256` file is generated when the image is built. Always verify
with `sha256sum -c eagle-os-1.0-amd64.hybrid.iso.sha256` (or
`certutil -hashfile ... SHA256` on Windows) before writing the image; the
check must pass before the stick is written.

## Known limitations

- **Secure Boot is unsupported.** The custom kernel is unsigned;
  firmware with Secure Boot enabled will reject it. Disable Secure Boot
  in firmware settings.
- **No release signing yet.** Downloads are verified with the published
  SHA-256 checksum only; there is no signed release or signed kernel in
  this version.
- **Low-RAM guidance.** 2 GB RAM is usable for the installer and the
  installed desktop, but 4 GB is recommended. The installer runs from the
  USB stick and copies the whole system to disk, so a slow stick makes a
  2 GB machine feel slower; use a good USB 3 stick. In virtual machines use
  at least 2 GB RAM and 2 vCPUs; power off after installation, detach the
  ISO from the VM optical drive, and start the VM again. Enable a USB
  tablet (absolute pointing) device if the mouse seems stuck in the
  installed desktop.
- **Install-only medium.** There is no live session and no persistence:
  the USB stick exists to install Eagle OS to a disk, and every change
  belongs on the installed system.
- **Manual updates.** Automatic apt timers are disabled in the image;
  run `sudo apt update && sudo apt upgrade` on the installed system.
  Archive kernel updates do not replace the custom `-eagle` kernel.
- **Installer scope.** The installer is a guided terminal tool, not a
  graphical dual-boot installer. Whole-disk mode erases the selected
  disk; installing alongside another system is at your own risk.
- **amd64 only, BIOS or UEFI.** No other architectures are built.

## Upgrade and installation note

There is no live session to upgrade: the USB stick only installs, so every
Eagle OS release is a fresh installation to disk. On an already installed
Eagle OS system, use `sudo apt update && sudo apt upgrade` for package
updates; a future Eagle OS release with a new custom kernel is a fresh
installation (back up your data first), not an apt upgrade. NVIDIA
proprietary drivers are not bundled; the open drivers and Mesa are
included, and Secure Boot must stay disabled for third-party kernel
modules.

Source: https://github.com/CyberRageAnonymous/eagle-os - build
instructions in [BUILD.md](BUILD.md).
