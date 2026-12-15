# Eagle OS 1.0 "Genesis" - usage guide

Eagle OS 1.0 "Genesis" is a live and installable operating system based on
Debian 13 (trixie). It provides an XFCE desktop, a custom
`6.12.121-eagle` kernel, a guided terminal installer, and a broad
penetration-testing and forensics toolkit. It is intended for people who
want a ready-to-use Debian desktop on modest hardware, and for security
practitioners who want their tools available in a live session or on an
installed system. The image is fully in English (US keyboard, UTC time,
`en_US.UTF-8` locale).

This guide covers downloading the image, writing it to USB, trying the
live session, installing to disk, updating the installed system, and
recovering from common problems. Build instructions are in
[BUILD.md](BUILD.md); problem-specific detail is in
[TROUBLESHOOTING.md](TROUBLESHOOTING.md).

## Requirements

| Item | Requirement |
| --- | --- |
| Computer | amd64 (x86-64) PC with legacy BIOS or UEFI firmware |
| Secure Boot | Must be **disabled** in firmware (see below) |
| RAM | 2 GB minimum; 4 GB recommended |
| USB stick | 8 GB or larger; a good USB 3 stick is strongly recommended |
| Disk (for installation) | At least 10 GiB for existing-partition mode; a whole disk for erase mode |
| Network | Optional for the live session; needed for updates after installation |

Live-media write speed matters on a 2 GB machine: the live system runs
from the USB stick, so a slow stick makes the desktop noticeably slower.
For virtual machines use at least 2 GB RAM and 2 vCPUs (see
[TROUBLESHOOTING.md](TROUBLESHOOTING.md) for the pointing-device note).

### Secure Boot is not supported

The custom kernel is unsigned, so firmware with Secure Boot enabled will
reject it. This is expected behaviour for this release, not a defect in
your download. Disable Secure Boot in the UEFI firmware settings before
booting the USB stick, and keep it disabled on the installed system.
There is no signed kernel or signed boot chain in this release, and
release signing is not yet implemented.

## Download and verify

Downloads are published on the GitHub Releases page:

- Releases: https://github.com/CyberRageAnonymous/eagle-os/releases

GitHub limits a single release asset to 2 GiB, and the hybrid ISO is
about 2.3-2.5 GiB. The v1.0 release therefore does **not** attach the ISO
as a single file. Download all of the following from the release page:

- `eagle-os-1.0-amd64.hybrid.iso.part-00`,
  `eagle-os-1.0-amd64.hybrid.iso.part-01`, and any further
  `.part-*` files listed for the release
- `eagle-os-1.0-amd64.hybrid.iso.sha256`
- `READ-ME-FIRST.txt` - read this first; it is the authoritative
  instruction for the assets actually attached to that release
- `join-eagle-os.sh` (Linux/macOS) or `join-eagle-os.bat` (Windows) -
  helper scripts that join the parts for you

Keep all parts in the same folder before joining them. If a future
release is under 2 GiB, a single
`eagle-os-1.0-amd64.hybrid.iso` plus its `.sha256` file may be attached
instead; in that case follow `READ-ME-FIRST.txt` and skip the join step.
Do not assume any particular release is a single-file download.

### Join the parts

Linux/macOS (or run `./join-eagle-os.sh`):

```bash
cat eagle-os-1.0-amd64.hybrid.iso.part-* > eagle-os-1.0-amd64.hybrid.iso
```

Windows, in `cmd.exe` (or run `join-eagle-os.bat`), joining **all** parts
in order - the example shows two parts; add `.part-02`, and so on, with
`+` between every part:

```bat
copy /b eagle-os-1.0-amd64.hybrid.iso.part-00+eagle-os-1.0-amd64.hybrid.iso.part-01 eagle-os-1.0-amd64.hybrid.iso
```

### Verify the checksum

Verify the joined ISO before writing it to USB.

Linux/macOS:

```bash
sha256sum -c eagle-os-1.0-amd64.hybrid.iso.sha256
```

The command must print `OK` for `eagle-os-1.0-amd64.hybrid.iso`. If it
reports a missing or mismatching file, a part is missing, out of order,
or corrupted: re-download the parts and join them again.

Windows (`cmd.exe`):

```bat
certutil -hashfile eagle-os-1.0-amd64.hybrid.iso SHA256
```

Compare the printed hash with the hash published for the release (in
`eagle-os-1.0-amd64.hybrid.iso.sha256` and in `READ-ME-FIRST.txt`). They
must match exactly. If they do not, do not write the image; download the
parts again.

## Create the USB stick

Writing the image overwrites the whole USB stick. Back up anything on it
first. You need a stick of 8 GB or larger; the joined ISO is about
2.3-2.5 GiB.

### balenaEtcher (recommended GUI, all platforms)

1. Install balenaEtcher from https://www.balena.io/etcher/
2. Choose "Flash from file" and select the joined
   `eagle-os-1.0-amd64.hybrid.iso`.
3. Select your USB stick as the target. Double-check that it is not a
   hard disk.
4. Flash the image and wait for verification to finish.

### Rufus on Windows (DD mode, not ISO mode)

1. Open Rufus, select the joined ISO, and select your USB stick.
2. When Rufus asks how to write the image, choose **DD mode**. Do not
   use ISO mode: ISO mode rewrites the partition layout, and the hybrid
   BIOS/UEFI image must be written byte-for-byte.
3. Start the write and wait for it to finish.

### `dd` on Linux

Identify the USB device first, for example with `lsblk`. The target is
the whole device, such as `/dev/sdX`, never a partition such as
`/dev/sdX1`:

```bash
lsblk
sudo dd if=eagle-os-1.0-amd64.hybrid.iso of=/dev/sdX bs=4M status=progress oflag=sync
```

Replace `/dev/sdX` with your USB device. **Warning:** `dd` destroys
everything on the target device with no undo. Writing to the wrong
device will erase that disk. Confirm the device name and size with
`lsblk` immediately before running the command.

### `dd` on macOS

Use balenaEtcher if you can; otherwise identify the stick with
`diskutil list` and write to the whole disk (for example `/dev/rdiskN`,
where `N` is the disk number shown by `diskutil`):

```bash
diskutil list
sudo dd if=eagle-os-1.0-amd64.hybrid.iso of=/dev/rdiskN bs=4m
diskutil eject /dev/rdiskN
```

As on Linux, an error here destroys the target device. Check the device
name twice before pressing Enter.

### Ventoy

Ventoy boots ISO files from a data partition instead of overwriting a
stick with the image. It can be used to try the live session, but it is
not the tested writing method for Eagle OS, and behaviour (boot times,
firmware compatibility, installer device detection) can differ from a
direct DD write. For installation, and for any machine that does not
boot the stick, write the image directly with balenaEtcher, Rufus (DD
mode), or `dd` as described above.

## Boot the USB stick

1. Insert the USB stick and power on. During the first screen, press the
   firmware boot-menu key and keep the firmware from applying any stored
   boot order instead. Common keys are F12, F11, F8, and Esc; the exact
   key depends on the manufacturer, so check the on-screen prompt or the
   machine manual.
2. In the firmware boot menu, select the USB stick. On a UEFI machine,
   choose the entry labelled with `UEFI` (for example
   `UEFI: USB ...`); on a legacy BIOS machine, choose the plain USB
   entry. The same hybrid image boots either way provided you select the
   entry matching the firmware mode.
3. **Make sure Secure Boot is disabled.** If the stick is rejected, the
   boot menu entry disappears, or firmware reports a security violation,
   enter the UEFI setup (often Del, F2, or via the boot menu), find the
   Secure Boot option, and disable it, then save and retry. The custom
   kernel is unsigned and will not boot with Secure Boot enabled.
4. The Eagle OS boot menu appears. It waits 10 seconds and then boots
   the default entry. Press Enter to boot immediately.

The BIOS (isolinux) and UEFI (GRUB) menus offer the same top-level
choices (only the **Utilities** submenu differs):

| Menu entry | What it does |
| --- | --- |
| **Try Eagle OS (live session)** | Default. Boots the live system with the normal kernel options (`quiet splash`). Use this first. |
| **Install Eagle OS on this computer** | Runs the installer on the text console before the live desktop. It asks for the user account and hostname first, then the disk. |
| **Try Eagle OS (safe graphics)** | Boots the live system with fallback graphics options (`nomodeset` and related parameters). Use this if the normal entry gives a black screen or a corrupted display. |
| **Utilities** | Sub-menu with medium verification and recovery helpers rather than a normal boot: UEFI firmware settings on UEFI, and the Hardware Detection Tool plus boot-from-first-hard-disk on BIOS. |

If nothing boots, work through the steps in
[TROUBLESHOOTING.md](TROUBLESHOOTING.md): checksum, write mode, boot
order, and Secure Boot are the usual causes.

## Try the live session

- The live session logs in automatically as `user` and goes straight to
  the XFCE desktop. If you log out or lock the screen, sign back in with
  password `live`. This account exists only for the live session.
- `sudo` for the live user needs no password. This is a live-session
  convenience only; the installer removes it (see below), together with
  the autologin drop-in, so the installed system always asks for the
  password.
- The desktop is XFCE. An **Install Eagle OS** shortcut is on the desktop
  and in the applications menu. Firefox ESR is installed.
- In a terminal, `eagle-info` prints a summary of the system, kernel,
  memory, disks, and network addresses.
- Connect to a network from the NetworkManager icon in the panel (top
  right), or from a terminal:

  ```bash
  nmcli dev wifi list
  nmcli dev wifi connect "YOUR-SSID" password "YOUR-PASSWORD"
  ```

  The image includes common Wi-Fi firmware (`firmware-iwlwifi`,
  `firmware-realtek`, `firmware-atheros`, `firmware-brcm80211`, and
  more). If no networks appear, see
  [TROUBLESHOOTING.md](TROUBLESHOOTING.md).
- Security and forensics tools are already installed; see "Security
  tools" below and [SECURITY_TOOLS.md](SECURITY_TOOLS.md).
- **Changes are not persistent.** The live system runs from the USB
  stick with a RAM overlay. Files, settings, and installed packages made
  in the live session are lost on reboot. Install to disk to keep them.
- On a 2 GB machine the desktop is usable but not roomy: keep the number
  of open applications small. Compressed swap (zram) and an
  out-of-memory guard are configured by default, and 4 GB of RAM is
  noticeably more comfortable. Close heavy applications before running
  the installer.

## Install Eagle OS to disk

> **Warning:** installation is destructive. Back up your data first.
> Whole-disk mode erases every partition on the selected disk, and
> existing-partition mode erases the contents of the selected partition.
> Do not remove the USB stick or power off while the installer runs.

Start the installer from the desktop icon **Install Eagle OS**, from the
boot menu entry **Install Eagle OS on this computer**, or in a terminal:

```bash
sudo eagle-installer
```

The installer is a terminal (`whiptail`) program. The boot-menu entry
runs it on tty1 before LightDM starts; the desktop icon and
`sudo eagle-installer` start the same program inside a QTerminal. It asks
a series of questions; read each one. It refuses to install onto the disk
that holds the running live medium. The steps, in order, are:

1. **Welcome and account.** The installer explains that it is
   destructive, then asks for the user account and hostname first, like
   Kali. Enter a username (default `user`) and its password twice.
   Passwords must be at least 12 characters and use three of: lowercase,
   uppercase, digits, symbols. The account is created with a home
   directory and is added to the `sudo` group; the root password is
   locked. The hostname defaults to `eagle-os`.
2. **Back up confirmation.** Confirm that you have backed up your data
   before anything on the disk is changed.
3. **Select target disk.** Choose the disk from the list (for example
   `/dev/sda` or `/dev/nvme0n1`). Loop, zram, optical, and RAM devices
   are not offered.
4. **Installation mode.** Choose either:
   - **Erase the whole disk and install Eagle OS**, or
   - **Use an existing partition as /**. Select the root partition when
     asked; its contents will be erased. The partition must be at least
     10 GiB and must not be an EFI, BIOS boot, Microsoft reserved or swap
     partition.
5. **Boot mode (UEFI machines).** The installer recommends UEFI boot.
   - Erase mode: a new 512 MB EFI system partition is created
     automatically on the selected disk.
   - Partition mode: enter an existing `vfat` EFI system partition on the
     selected disk (a candidate is pre-filled). Because that partition is
     kept, the installer asks before replacing its fallback boot loader
     (`EFI/BOOT/BOOTX64.EFI`) - that file may belong to another operating
     system.
   Choosing BIOS boot instead is possible, but the installer warns that a
   UEFI-only machine may refuse to start the result.

   If the machine booted in legacy BIOS mode, the installed system uses
   BIOS boot. On a GPT disk, BIOS boot needs a 1 MB `ef02` BIOS boot
   partition; erase mode creates one automatically. In partition mode on
   a GPT disk without one, GRUB installation will fail - add an `ef02`
   partition first (for example with `gdisk`), or use erase mode.
6. **Filesystem.** Choose `ext4` (the reliable default) or `btrfs` for
   the root partition.
7. **Final confirmation.** Erase mode: read the warning, confirm, then
   type the exact device path (for example `/dev/sda`) when asked. If the
   typed path does not match, nothing is changed and the installer stops.
   Partition mode: select the partition to use as `/`, then confirm that
   its contents will be erased. Other partitions on the disk are left in
   place.
8. **Partitioning and formatting.** The installer writes the partition
   table if needed, formats the partitions, and mounts the target system.
9. **Copying.** The live system is copied to the disk. This can take
   several minutes, especially from a slow USB stick on a 2 GB machine.
   Leave the machine alone until it finishes.
10. **Boot loader and cleanup.** The installer writes `/etc/fstab` by
    UUID, applies the hostname and creates the account you entered first,
    removes live-only state (the passwordless sudo rule, live autologin,
    the live machine-id is reset to an empty file so the installed system
    generates its own, console autologin drop-ins, live-tools, live-boot
    and live-config; the live `user` account is removed, and recreated
    under the name and password you chose if you kept the default),
    regenerates the initramfs and verifies that it contains no live-boot
    components, then installs GRUB. On UEFI it writes the removable
    fallback loader and, when the firmware permits it, adds an `Eagle OS`
    NVRAM boot entry.
11. **Reboot.** The installer asks whether to reboot now. Remove the USB
    stick before or during the reboot so the firmware boots from the
    disk you installed to.

Installing next to another operating system is done at your own risk; the
installer does not check for, or configure menu entries for, other
systems. If the installer cannot see the target disk at all, check for
RAID or Intel RST storage mode in firmware - see
[TROUBLESHOOTING.md](TROUBLESHOOTING.md).

### First boot after installation

1. Remove the USB stick and boot from the installed disk.
2. The GRUB menu offers Eagle OS. Log in with the username and password
   you chose during installation.
3. `sudo` now prompts for **your** password. There is no passwordless
   sudo and no autologin on the installed system, and the root password
   is locked, so use your own account with `sudo` for administration.
4. Set your own locale, keyboard layout, and time zone in XFCE Settings
   if the defaults (English (US), US keyboard, UTC) do not match your
   region.

### Updates and security checks

Updates are manual on the installed system (daily apt timers are
disabled in the image). Run:

```bash
sudo apt update && sudo apt upgrade
```

This uses the Debian trixie repositories configured in the image.
`sudo apt full-upgrade` additionally handles dependency-changing
upgrades. After updating, check the security defaults:

```bash
sudo ufw status verbose
sudo aa-status
```

The firewall is enabled with a default-deny incoming policy, and AppArmor
is enabled with its profiles loaded for the services shipped in the
image. An SSH server is not installed, so no remote-login service is
listening by default. See [SECURITY_TOOLS.md](SECURITY_TOOLS.md) for the
toolkit and repository policy.

Note that the installed system keeps the custom `-eagle` kernel from the
image; Debian kernel packages from the archive are a separate product.
Because the kernel is unsigned, keep Secure Boot disabled when installing
third-party drivers or kernel modules.

## Security tools

Eagle OS ships a broad, Debian-based penetration-testing and forensics
toolkit, plus Metasploit Framework from a strictly pinned Kali source
(`metasploit-framework`, pinned so Kali does not replace Debian packages).
Categories include:

| Category | Examples |
| --- | --- |
| Recon and scanning | `nmap`, `masscan`, `arp-scan`, `hping3`, `dnsrecon` |
| Web testing | `nikto`, `sqlmap`, `gobuster`, `ffuf`, `whatweb` |
| Sniffing and MITM | `tcpdump`, `tshark`, `dsniff`, `bettercap`, `ettercap-text-only` |
| Wireless | `aircrack-ng`, `reaver`, `hcxdumptool`, `hcxtools`, `macchanger` |
| Passwords | `hashcat`, `john`, `hydra`, `medusa`, `crunch` |
| Exploitation | `metasploit-framework` |
| Forensics and reverse engineering | `sleuthkit`, `testdisk`, `binwalk`, `rkhunter`, `lynis`, `gdb`, `apktool` |
| Anonymity and tunnels | `tor`, `torsocks`, `proxychains4`, `openvpn`, `wireguard-tools` |

Use these tools only on systems you own or have explicit permission to
test. Most tools need root privileges for raw sockets, monitor mode, or
packet capture, for example `sudo nmap ...`. The full list and legal
notes are in [SECURITY_TOOLS.md](SECURITY_TOOLS.md). Additional packages
can be installed on a running system with `sudo apt install <package>`.

## Customising the desktop

- **Appearance:** Settings -> Appearance (Arc Dark and Papirus Dark are
  the shipped defaults).
- **Wallpaper:** right-click the desktop for Desktop Settings. Six
  supplied wallpapers are installed under
  `/usr/share/backgrounds/eagle/`; the default,
  `/usr/share/backgrounds/eagle/eagle-wallpaper.png`, is a generated
  1920x1080 alias of the cobalt "cobalt-halo" artwork.
- **Panel and menus:** right-click the panel; the Whisker menu is the
  applications menu.
- **Terminal:** QTerminal is the default (`Super+Return` or the panel
  icon). It ships the Kali-Dark palette, Fira Code, and Kali's two-line
  prompt with box-drawing separators, using Kali's colours (green/blue
  for users, bright blue/red for root). Edit the system defaults in
  `/etc/xdg/qterminal.org/qterminal.ini`; personal changes go to
  `~/.config/qterminal.org/qterminal.ini`.
- **Everyday tools:** **Root Terminal** (`sudo -i` inside QTerminal),
  **PowerShell 7** (`pwsh` inside QTerminal), **Notepad** (Mousepad) and
  the usual Xfce utilities are in the Whisker menu. Root Terminal uses
  your own sudo password; the live `user` has passwordless sudo.

Settings changed in the live session are lost on reboot. Settings on the
installed system are saved in your home directory.

## Persistence

Persistence is **not implemented**. There is no persistence partition or
overlay saved to the USB stick: everything done in the live session is
discarded on reboot. Install to disk to keep files, settings, and
packages.

## Troubleshooting

The detailed version of this section is
[TROUBLESHOOTING.md](TROUBLESHOOTING.md). The short answers:

- **Black screen after the boot menu:** reboot and choose
  **Try Eagle OS (safe graphics)**. If that reaches the desktop and you
  install from there, add `nomodeset` to `GRUB_CMDLINE_LINUX_DEFAULT` in
  `/etc/default/grub` on the installed system and run
  `sudo update-grub`.
- **Mouse seems stuck in a virtual machine:** the virtual mouse is
  probably in relative/PS2 mode. Enable USB tablet (absolute pointing)
  support in the VM settings, or add a PS/2 mouse, then reboot the guest.
  Give the VM at least 2 GB RAM and 2 vCPUs.
- **No Wi-Fi networks:** check that the adapter is detected (`lspci -nnk`,
  `ip link`) and whether the kernel asked for missing firmware
  (`dmesg | grep -i firmware`). Install the matching firmware package
  from Debian `non-free-firmware` if needed.
- **Checksum mismatch:** the joined ISO is corrupt or incomplete.
  Re-download all `.part-*` files, join them again, and re-verify before
  writing the stick.
- **USB stick does not boot:** re-check the checksum, write mode (DD
  mode for Rufus), boot order in the firmware boot menu, UEFI-versus-BIOS
  entry, and that Secure Boot is disabled.
- **Secure Boot rejection:** expected with the unsigned custom kernel.
  Disable Secure Boot in firmware setup; do not search for a signed
  image for this release.
- **Installer cannot see the disk:** switch firmware storage settings
  from RAID / Intel RST mode to AHCI/NVMe mode if they are set that way,
  then reboot the live session and check `lsblk`. A disk in RAID mode is
  not visible as a plain block device to the installer.
- **Low memory:** 2 GB is the minimum; close applications, prefer the
  safe-graphics entry only if needed, use a fast USB 3 stick for the
  live medium, and consider 4 GB of RAM. Do not run heavy upgrades in the
  live session.

## Recovery and uninstalling

If the installed system will not boot, boot the live USB again, open a
terminal, and repair the installed system from a chroot:

```bash
lsblk
sudo mount /dev/sdX2 /mnt
sudo mount /dev/sdX1 /mnt/boot/efi   # UEFI only; adjust device names
sudo mount --rbind /dev /mnt/dev
sudo mount --rbind /proc /mnt/proc
sudo mount --rbind /sys /mnt/sys
sudo chroot /mnt /bin/bash
```

Inside the chroot you can reinstall the boot loader (`grub-install ...`
followed by `update-grub`), edit `/etc/default/grub`, or reset a user
password with `passwd <user>`. Exit, unmount with
`sudo umount -R /mnt`, remove the USB stick, and reboot. The installer
log is at `/var/log/eagle-installer.log` on the live system and on the
installed disk.

To remove Eagle OS, boot any other installation or recovery medium,
back up anything you still need from the Eagle OS partitions **first**,
then delete or reformat those partitions with that medium's tools. The
live USB stick is unaffected by installation: re-writing it (or simply
reformatting it in another operating system) removes the live image from
the stick.

## Keyboard, locale, and time zone defaults

| Setting | Default |
| --- | --- |
| Locale | `en_US.UTF-8` |
| Keyboard layout | `us` (pc105) |
| Time zone | `UTC` |
| Hostname (installed) | `eagle-os` (change during installation) |

Change them in XFCE Settings, or from the command line on the installed
system:

```bash
sudo dpkg-reconfigure keyboard-configuration
sudo dpkg-reconfigure tzdata
sudo update-locale LANG=en_US.UTF-8
```

See also: [README](../README.md),
[TROUBLESHOOTING.md](TROUBLESHOOTING.md),
[SECURITY_TOOLS.md](SECURITY_TOOLS.md),
[BUILD.md](BUILD.md), [RELEASE_NOTES.md](RELEASE_NOTES.md)
