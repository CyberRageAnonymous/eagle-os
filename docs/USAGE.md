# Eagle OS 1.0.2 "Genesis" - usage guide

Eagle OS 1.0.2 "Genesis" is an install-only operating system based on
Debian 13 (trixie). It provides an XFCE desktop, a custom
`6.12.121-eagle` kernel, a guided terminal installer, and a broad
penetration-testing and forensics toolkit. It is intended for people who
want a ready-to-use Debian desktop on modest hardware, and for security
practitioners who want their tools available on an installed system.

The ISO never boots a live desktop. Its first boot screen is a plain
text GRUB menu, visible for 10 seconds on a fresh boot, with **Install
Eagle OS** as the default entry; if you do nothing, the installer starts
automatically. When an installation already exists, the installed system
boots automatically after a 2-second hidden delay (hold Esc during those
2 seconds to show the text menu). The filesystem on the boot medium
exists only internally to run the text (whiptail) installer - the live
account is locked and LightDM is disabled on the boot medium, so there
is no live login to sign into. The installer applies your language
(English), keyboard layout, and time zone choices to the installed
system.

The installer detects whether it is running in a virtual machine
(VirtualBox, VMware, QEMU/KVM, Hyper-V, Xen) or on physical hardware
and shows that environment, the boot medium, and the target disk
identity on the welcome, target-disk, confirmation, and summary
screens. When an Eagle OS installation already exists, the GRUB boot
menu on both BIOS and UEFI defaults to **Boot installed Eagle OS** and
starts it automatically after a 2-second hidden delay, and the installer
warns before overwriting an existing installation.

This guide covers downloading the image, writing it to USB, the boot
menu, installing to disk, the first boot of the installed system,
everyday use (sudo, updates, tools, wallpapers), and recovering from
common problems. Build instructions are in
[BUILD.md](BUILD.md); problem-specific detail is in
[TROUBLESHOOTING.md](TROUBLESHOOTING.md).

## Requirements

| Item | Requirement |
| --- | --- |
| Computer | amd64 (x86-64) PC with legacy BIOS or UEFI firmware |
| Secure Boot | **Not supported** - boot with Secure Boot disabled (see below) |
| RAM | 2 GB minimum (usable); 4 GB recommended |
| USB stick | 8 GB or larger; a good USB 3 stick is strongly recommended |
| Disk (for installation) | At least 16 GiB (20 GiB or more recommended) for Manual mode; a whole disk for Guided (erase) mode |
| Network | Needed for updates after installation |

USB write speed matters on a 2 GB machine: the installer runs from the
USB stick and copies the system from it, so a slow stick makes
installation noticeably slower. For virtual machines use at least 2 GB
RAM and 2 vCPUs (see [TROUBLESHOOTING.md](TROUBLESHOOTING.md) for the
pointing-device note).

### Secure Boot is not supported

The custom `6.12.121-eagle` kernel is unsigned, so firmware with Secure
Boot enabled will reject it. This is expected behaviour for this
release, not a defect in your download. Disable Secure Boot in the UEFI
firmware settings before booting the USB stick (or use Setup Mode/CSM
as appropriate for your firmware), and keep Secure Boot disabled on the
installed system. There is no Eagle OS release signature and no signed
kernel in this release.

## Download and verify

The hybrid BIOS/UEFI ISO is well over 2 GiB, which is larger than
GitHub's 2 GiB release-asset limit, so it is **not** a GitHub Release
asset. There is no release page for it. Every successful build of the
"Build Eagle OS" workflow publishes the image as a GitHub Actions
artifact; the website's download manifest is updated only for builds the
owner approves with the **Publish approved build** workflow:

- Workflow:
  https://github.com/CyberRageAnonymous/eagle-os/actions/workflows/build.yml
- Artifact: `iso` (a zip containing `eagle-os-1.0.2-amd64.hybrid.iso` and
  `eagle-os-1.0.2-amd64.hybrid.iso.sha256`); retained for 30 days.

Open the newest successful run on the Actions page, go to the Artifacts
section, and download the `iso` artifact, or use the GitHub CLI:

```bash
gh run list -R CyberRageAnonymous/eagle-os --workflow build.yml --limit 5
gh run download <run-id> -R CyberRageAnonymous/eagle-os -n iso
```

### Verify the checksum

Verify the ISO before writing it to USB.

Linux/macOS:

```bash
sha256sum -c eagle-os-1.0.2-amd64.hybrid.iso.sha256
```

The command must print `OK` for `eagle-os-1.0.2-amd64.hybrid.iso`. If it
reports a missing or mismatching file, the download is incomplete or
corrupted: download the artifact again.

Windows (`cmd.exe`, after unzipping the artifact):

```bat
certutil -hashfile eagle-os-1.0.2-amd64.hybrid.iso SHA256
```

Compare the printed hash with the value in
`eagle-os-1.0.2-amd64.hybrid.iso.sha256`. They must match. If they
do not, do not write the image; download the artifact again.

## Create the USB stick

Writing the image overwrites the whole USB stick. Back up anything on it
first. You need a stick of 8 GB or larger; the ISO is well over 2 GiB.

### balenaEtcher (recommended GUI, all platforms)

1. Install balenaEtcher from https://www.balena.io/etcher/
2. Choose "Flash from file" and select
   `eagle-os-1.0.2-amd64.hybrid.iso`.
3. Select your USB stick as the target. Double-check that it is not a
   hard disk.
4. Flash the image and wait for verification to finish.

### Rufus on Windows (DD mode, not ISO mode)

1. Open Rufus, select the ISO, and select your USB stick.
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
sudo dd if=eagle-os-1.0.2-amd64.hybrid.iso of=/dev/sdX bs=4M status=progress oflag=sync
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
sudo dd if=eagle-os-1.0.2-amd64.hybrid.iso of=/dev/rdiskN bs=4m
diskutil eject /dev/rdiskN
```

As on Linux, an error here destroys the target device. Check the device
name twice before pressing Enter.

### Ventoy

Ventoy boots ISO files from a data partition instead of overwriting a
stick with the image. It is not the tested writing method for Eagle OS,
and behaviour (boot times, firmware compatibility, installer device
detection) can differ from a direct DD write. For installation, and for
any machine that does not boot the stick, write the image directly with
balenaEtcher, Rufus (DD mode), or `dd` as described above.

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
   Secure Boot option, and disable it (or use Setup Mode/CSM as
   appropriate for your firmware), then save and retry. The custom
   kernel is unsigned and will not boot with Secure Boot enabled.
4. The Eagle OS first boot screen appears as a plain text GRUB menu and
   stays visible for 10 seconds on a fresh boot. Press Enter to start
   the installer immediately, or do nothing and the installer starts
   automatically when the timeout expires. If an Eagle OS installation
   is found, it boots automatically after a 2-second hidden delay; hold
   Esc during those 2 seconds to show the menu and choose **Install
   Eagle OS** instead.

### Boot menu entries

BIOS and UEFI boot the same plain text GRUB menu: the console only, with
no graphical theme, splash image, font loading, video driver probing or
PC-speaker beep. On a fresh boot it offers **Install Eagle OS** as the
default entry, with the menu visible for 10 seconds. There are no
live-session entries, no "Try Eagle OS" entry, and no "safe graphics"
entry, because the medium boots straight into the installer. Selecting
**Install Eagle OS**, or letting the 10 seconds run out, starts the text
installer. There is no live desktop and no login on the boot medium.

The menu also offers **Boot installed Eagle OS**. GRUB searches for the
`/etc/eagle-os/installed` marker that the installer writes on the target
after installing GRUB; when it is found on either BIOS or UEFI, that
entry becomes the default and the menu is hidden, so the installed
system starts automatically after a 2-second hidden delay. Holding Esc
during those 2 seconds shows the text menu, where **Install Eagle OS**
remains selectable for a reinstall. A reboot with the stick or ISO still
attached therefore starts the installed system by default.

| Menu | Entry | What it does |
| --- | --- | --- |
| BIOS and UEFI (GRUB) | **Install Eagle OS** | Default on a fresh boot with a visible 10-second menu; boots the installer with `eagle.installer=1`. |
| BIOS and UEFI (GRUB) | **Boot installed Eagle OS** (`id=eagle-installed`) | Default with a 2-second hidden delay when `/etc/eagle-os/installed` is found; loads the installed system's GRUB configuration. Hold Esc during the delay to show the menu. |

If the screen stays black after the boot menu, the graphics driver may
be the problem. There is no safe-graphics boot entry on this
install-only image; instead, highlight **Install Eagle OS**, press `e`
to edit the entry, add `nomodeset` to the `linux` line, and boot with
Ctrl-X or F10.
See the troubleshooting section below.

If it does not boot, work through the steps in
[TROUBLESHOOTING.md](TROUBLESHOOTING.md): checksum, write mode, boot
order, and Secure Boot are the usual causes.

## Installing in a virtual machine

Eagle OS installs normally in VirtualBox, VMware, QEMU/KVM with
virt-manager, Hyper-V, and other x86 hypervisors. Give the VM at least
2 GB RAM, 2 vCPUs, and a virtual hard disk of at least 16 GiB (20 GiB
or more recommended, given the expanded security toolkit), and attach
the ISO to the VM's optical drive.

The installer detects the virtual machine from firmware and CPU
virtualization data and displays it on the welcome, target-disk,
confirmation, and summary screens. A VM is only offered the disks
attached to it, so the host's disks do not appear unless you attached
or passed them through to the VM. A physical disk passed
through to the VM appears as a normal target disk and is erased if you
select it.

When installation finishes, the completion screen shows **Power off
(recommended)**, **Reboot now**, and **Show boot instructions**. The
recommended sequence is:

1. Choose **Power off** (the default).
2. Detach the installer ISO from the VM's optical drive, for example:
   - **VirtualBox:** Settings > Storage > select the optical drive >
     remove the ISO (or Devices > Optical Drives > Remove disk from
     virtual drive).
   - **VMware:** VM > Settings > CD/DVD > disconnect the drive and clear
     "Connect at power on".
   - **QEMU / virt-manager:** open the VM details, select the CD-ROM
     device, and click Disconnect. Or list the targets with
     `virsh domblklist <vm-name> --details` and eject the CD-ROM with
     `virsh change-media <vm-name> <target> --eject`.
   - **Hyper-V:** Media > DVD Drive > Eject, or remove the DVD drive in
     VM settings.
3. Start the VM again. If the ISO is still attached, the GRUB boot
   menu detects the installed system and defaults to **Boot installed
   Eagle OS**, starting it automatically after a 2-second hidden delay
   on both BIOS and UEFI. If the VM still boots the installer menu, move
   the hard disk above the CD/DVD drive in the VM's boot order, or hold
   Esc during the 2-second delay to show the menu and choose **Boot
   installed Eagle OS**.

If you choose **Reboot now** without detaching the ISO, the machine
starts the installed system automatically after the 2-second hidden
delay once the installation marker is found. Detaching the ISO first
avoids the ISO boot menu.

## Install Eagle OS to disk

> **Warning:** installation is destructive. Back up your data first.
> Guided mode erases every partition on the selected disk, and Manual
> mode erases the contents of the selected partition. Do not remove the
> USB stick or power off while the installer runs.

The installer is the only purpose of the boot medium: the filesystem on
the stick exists only internally to run this text (whiptail) installer,
the live account on the medium is locked, and LightDM is disabled
there, so there is no desktop and no login.
Boot the stick, press Enter at the first boot screen (or wait out the
10-second menu), and the installer starts. It refuses to install onto the
disk that holds the running boot medium. Read each prompt carefully.

Before the disk is written, every question has a visible **Back** control
(Cancel or No on ordinary prompts, Back on Yes/No confirmations, or Escape):
it returns to the previous question and keeps the answers you already
entered. On the first screen (**Welcome**) the button is **Exit installer**;
there is no previous step. Once you accept the final confirmation,
partitioning starts and there is no Back path any more.

1. **Welcome.** The installer shows the detected environment (virtual
   machine or physical machine), the boot medium, and a warning that
   installation is destructive. If an existing Eagle OS installation is
   found, it warns first and defaults to **No**; continuing from there
   means you intend to overwrite it.
2. **Language.** Choose the language. The offered language is English.
3. **Keyboard layout.** Choose one of: `us`, `gb`, `de`, `fr`, `es`,
   `it`, `ru`, `tr`, `ir`.
4. **Time zone.** Choose one of: UTC, Asia/Tehran, Europe/London,
   Europe/Berlin, Europe/Paris, Europe/Madrid, Europe/Rome,
   Europe/Moscow, Europe/Istanbul, America/New_York, America/Chicago,
   America/Denver, America/Los_Angeles, Asia/Tokyo, Australia/Sydney.
5. **Hostname.** Enter the hostname for the installed system.
6. **Domain (optional).** Leave it blank for no domain.
7. **User account.** Enter a username, your full name, and a password
   (typed twice). Passwords must be at least 8 characters and at most
   128 characters long, with no forced character classes; a longer mix
   of letters, digits and symbols is safer. The password must not
   contain or equal the username. The password is set on the target
   system directly, so the target system's PAM complexity settings
   cannot reject it. The account is created with a home directory and
   your full name, and is added to the `sudo` group; the root account
   stays locked on the installed system. Back inside this step returns
   to the previous account prompt; for security the password fields are
   not pre-filled and must be typed again.
8. **Backup confirmation.** Confirm that you have backed up your data
   before anything on the disk is changed.
9. **Select target disk.** Choose the disk from the list (for example
   `/dev/sda` or `/dev/nvme0n1`). Loop, zram, optical, and RAM devices
   are not offered. The screen shows the detected environment and the
   size/model of each disk. In a VM it lists disks attached to that VM
   (including any physical disk passed through to it).
10. **Installation mode.** Choose either:
    - **Guided - use the entire disk** - erases the selected disk and
      installs Eagle OS on it, or
    - **Manual - use an existing partition** - installs on an existing
      partition, which becomes `/`. Its contents will be erased. The
      partition must be at least 16 GiB and must not be an EFI, BIOS
      boot, Microsoft reserved or swap partition. Other partitions on
      the disk are left in place.
11. **Root partition (Manual mode only).** Choose the partition that
    will become `/`. Its contents will be erased.
12. **Boot mode (UEFI machines only).** If the machine booted in UEFI
    mode, choose UEFI boot (the default and recommended choice) or
    BIOS/legacy boot. Choosing BIOS on a UEFI machine shows a warning
    and requires confirmation. Machines that booted in legacy BIOS mode
    skip this step and install for BIOS boot. On a GPT disk, BIOS boot
    needs a 1 MB `ef02` BIOS boot partition; Guided mode creates one
    automatically. In Manual mode on a GPT disk without one, GRUB
    installation will fail - add an `ef02` partition first (for example
    with `gdisk`), or use Guided mode.
13. **ESP handling (UEFI boot + Manual mode only).** Enter an existing
    `vfat` EFI system partition on the selected disk (a candidate is
    pre-filled). Because that partition is kept, the installer then
    asks before replacing its fallback boot loader
    (`EFI/BOOT/BOOTX64.EFI`) - that file may belong to another operating
    system. In Guided mode a new 512 MB EFI system partition is created
    automatically on the selected disk.
14. **Filesystem.** Choose `ext4` (the reliable default) or `btrfs` for
    the root partition.
15. **Installation summary.** Check the summary screen before
    confirming: detected environment, boot medium, language, keyboard
    layout, time zone, hostname, domain, user, root login locked (use
    sudo), disk, mode, filesystem, and boot mode. Then confirm.
    - Guided mode: read the warning (it repeats the detected environment
      and disk identity), confirm, then type the exact device path (for
      example `/dev/sda`) when asked. If the typed path does not match,
      nothing is changed and you return to the summary; Back in the
      confirmations also returns to the summary.
    - Manual mode: confirm that the contents of the selected partition
      will be erased (the confirmation also shows the detected
      environment). Back returns to the summary.
16. **Partitioning and formatting.** The installer writes the partition
    table if needed, formats the partitions, and mounts the target
    system.
17. **Copying.** The system is copied to the disk while a progress bar
    runs. This can take several minutes, especially from a slow USB
    stick on a 2 GB machine. Leave the machine alone until it finishes.
18. **Boot loader and cleanup.** The installer:
    - writes `/etc/fstab` by UUID;
    - applies your language/locale, keyboard layout, time zone, and
      hostname/domain choices;
    - creates the user account (with your full name) and adds it to the
      `sudo` group, with the root account locked;
    - removes live-only artifacts from the installed system: the live
      account, autologin, the live sudo rule, installer
      launchers/services, machine-id (reset to an empty file so the
      installed system generates its own), and live-boot configs;
    - regenerates the initramfs and verifies that it contains no
      live-boot components;
    - then installs GRUB. On UEFI it writes the removable fallback
      loader, adds an `Eagle OS` NVRAM boot entry when the firmware
      permits it, and moves the entry created by this install to the
      front of the UEFI `BootOrder` (it logs a warning if the firmware
      rejects or ignores the change, and never promotes an older entry).
      On BIOS it writes the boot loader to the selected disk.
    - writes `/etc/eagle-os/installed` on the target with the installed
      version, timestamp, environment, disk, root partition, and
      filesystem. The ISO boot menus use this marker to detect an
      installed system; it is never present on the ISO itself.
19. **Installation complete.** The installer shows **Power off
    (recommended)**, **Reboot now**, and **Show boot instructions**.
    **Power off** is the default and is the recommended choice: detach
    the USB stick or virtual ISO, then start the machine again. **Show
    boot instructions** lists per-hypervisor ISO detach steps. If you
    choose **Reboot now**, the boot menu finds the installed system and
    starts it automatically after a 2-second hidden delay, even with
    the boot medium still attached.

Two exits to know about:

- **Going back** with Back (or Escape) returns to the previous question
  with your answers kept; Back on the first screen exits the installer.
  Exiting shows an "Installation cancelled" message and powers the
  machine off. There is no fallback to a desktop on the boot medium;
  start the machine again (with the medium still attached if you are
  retrying) to retry.
- A **failed installation** shows the log at
  `/var/log/eagle-installer.log`, unmounts the target, and powers the
  machine off. When the target filesystem is mounted, the log is also
  copied to `/var/log/eagle-installer.log` on that filesystem before it
  is unmounted. Check the log, fix the cause, and start the machine again
  with the install medium to try once more.

Installing next to another operating system is done at your own risk; the
installer does not check for, or configure menu entries for, other
systems. If the installer cannot see the target disk at all, check for
RAID or Intel RST storage mode in firmware - see
[TROUBLESHOOTING.md](TROUBLESHOOTING.md).

## First boot after installation

1. Remove or detach the USB stick or virtual ISO and start the machine
   (or boot the installed disk from the firmware boot menu). If the
   installer boot menu appears anyway, hold Esc during the first 2
   seconds to show the text menu and choose **Boot installed Eagle OS**;
   otherwise it is the default and the installed system starts
   automatically after a 2-second hidden delay. On a VM, also check that
   the hard disk is above the CD/DVD drive in the VM boot order.
2. The installed system boots automatically: there is no visible GRUB
   menu during a normal boot (it is hidden with a 2-second delay). Hold
   Esc during those first 2 seconds to show the plain text GRUB menu if
   you need to change the boot entry. That fallback menu contains only
   Eagle OS (and its Advanced options), with no firmware-setup shortcut
   and no recovery entry. If you need a rescue shell, hold Esc (or Shift)
   during the first 2 seconds, press `e` on the Eagle OS entry, append
   `systemd.unit=rescue.target` (or `single`) to the `linux` line, and
   boot with Ctrl-X or F10. The LightDM greeter then appears and asks for
   your password - there is no autologin on the installed system. Log in
   with the username and password you chose during installation.
3. You land on the XFCE desktop (in English, with the keyboard layout
   and time zone you picked in the installer already applied), with
   QTerminal, the security tools menu (**Applications > Eagle
   Security**), and the six supplied wallpapers (default: the cobalt
   "cobalt-halo" artwork).
4. Administration is via `sudo`: `sudo` prompts for **your** password
   (password required, no NOPASSWD). The root account is locked, so use
   your own account with `sudo` - see the next section. You can change
   locale, keyboard layout, or time zone later in XFCE Settings if you
   need to.

## Using the installed system

### sudo and the Root Terminal

- The root account is locked on the installed system. To administer the
  machine, use the account you created during installation, which is in
  the `sudo` group: `sudo` asks for that account's password.
- The **Root Terminal** in the applications menu runs `sudo -k -i`
  inside QTerminal, so it always prompts for your user's password
  before giving you a root shell. Close the window to leave the root
  shell.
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

- On a 2 GB machine the desktop is usable but not roomy: keep the number
  of open applications small. Compressed swap (zram), an out-of-memory
  guard, a trimmed live/installer initramfs and a zstd squashfs image are
  configured by default, and 4 GB of RAM is noticeably more comfortable.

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

The custom `-eagle` kernel is not in any apt repository, so apt never
replaces it. Debian kernel packages from the archive are a separate
product.
Because the kernel is unsigned, keep Secure Boot disabled when installing
third-party drivers or kernel modules. Optional security daemons are
installed but disabled at boot; enable only the ones you need on demand
(`sudo systemctl start <unit>`) rather than running several firewalls or
IDS engines at once.

## Security tools

Eagle OS ships a 594-entry security toolkit on top of Debian 13
(trixie): 144 core tools plus a 450-package extended set (385 in 1.0 plus
65 added in 1.0.1). All are Debian
packages except Metasploit Framework (`metasploit-framework`), which
comes from a strictly pinned Kali source (pinned so Kali does not replace
Debian packages). 149 curated launchers are grouped under
**Applications > Eagle Security**; the remaining command-line tools are
installed and run from any terminal (see [SECURITY_TOOLS.md](SECURITY_TOOLS.md)
for how to find binaries). Categories include:

| Category | Examples |
| --- | --- |
| Recon, scanning and network analysis | `nmap`, `masscan`, `arp-scan`, `hping3`, `zmap`, `dnsrecon`, `suricata`, `netsniff-ng` |
| Web testing and exploitation | `nikto`, `sqlmap`, `gobuster`, `ffuf`, `whatweb`, `websploit`, `metasploit-framework` |
| Sniffing and MITM | `tcpdump`, `tshark`, `dsniff`, `bettercap`, `ettercap-text-only`, `tcpflow`, `sslsplit` |
| Wireless, RF and SDR | `aircrack-ng`, `reaver`, `hcxdumptool`, `hcxtools`, `wifite`, `rtl-sdr`, `hackrf`, `gqrx-sdr` |
| Passwords, hashing and cryptanalysis | `hashcat`, `john`, `hydra`, `medusa`, `ophcrack`, `hashid`, `keepassxc`, `rhash` |
| Forensics and anti-malware | `sleuthkit`, `testdisk`, `binwalk`, `guymager`, `clamav`, `yara`, `lynis`, `rkhunter` |
| Reverse engineering and fuzzing | `gdb`, `lldb`, `apktool`, `python3-ropgadget`, `afl++`, `zzuf`, `zydis-tools` |
| Anonymity and tunnels | `tor`, `torsocks`, `proxychains4`, `openvpn`, `wireguard-tools`, `sshuttle`, `onionshare-cli` |
| Hardware, embedded, mobile and SDR | `flashrom`, `openocd`, `avrdude`, `urjtag`, `i2c-tools`, `pcscd`, `yubikey-manager`, `esptool`, `dfu-util`, `stlink-tools`, `adb`, `rtl-433`, `cardpeek` |
| Hardening and network defence | `ufw`, `apparmor`, `fail2ban`, `crowdsec`, `firejail`, `openscap-scanner`, `tripwire`, `usbauth` |

Optional security daemons (for example `fail2ban`, `crowdsec`, `tor`,
`suricata`, `opensnitch`, `hostapd`, `dnsmasq`, `shorewall`, `firehol`
and ClamAV's update timer) are installed but disabled at boot so they do
not consume RAM, open ports or interfere with the default UFW firewall.
Start one on demand with `sudo systemctl start <unit>` (see
[SECURITY_TOOLS.md](SECURITY_TOOLS.md#optional-security-services)).

Use these tools only on systems you own or have explicit permission to
test. Most tools need root privileges for raw sockets, monitor mode, or
packet capture, for example `sudo nmap ...`. The full list, launcher
notes, hardware requirements and legal notes are in
[SECURITY_TOOLS.md](SECURITY_TOOLS.md). Additional packages can be
installed on a running system with `sudo apt install <package>`.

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
- **Everyday tools:** **Root Terminal** (`sudo -k -i` inside QTerminal;
  it prompts for your user's password), **PowerShell 7** (`pwsh` inside
  QTerminal), **Notepad** (Mousepad) and the usual Xfce utilities are
  in the Whisker menu.

Settings changed on the installed system are saved in your home
directory.

## Troubleshooting

The detailed version of this section is
[TROUBLESHOOTING.md](TROUBLESHOOTING.md). The short answers:

- **Black screen after the boot menu:** the install medium already
  disables Plymouth and console blanking, activates tty1, and prefers
  the local VGA console over serial output. If the screen is still
  black, the graphics driver is likely the cause. There is no
  safe-graphics boot entry on this install-only image, and BIOS and UEFI
  use the same text GRUB menu; highlight **Install Eagle OS** (or **Boot
  installed Eagle OS**), press `e` to edit the entry, add `nomodeset`
  (or `vga=normal`) to the `linux` line, and boot with Ctrl-X or F10. On
  the installed system, hold Esc during the first 2 seconds to show the
  hidden text menu before editing its entry. If the installed system
  reaches the desktop but boots to a black screen afterwards, add
  `nomodeset` to `GRUB_CMDLINE_LINUX_DEFAULT` in `/etc/default/grub` on
  the installed system and run `sudo update-grub`.
- **Need a rescue shell on the installed system:** recovery entries are
  disabled and the normal menu is hidden. Hold Esc (or Shift) during the
  first 2 seconds of boot to show the plain text menu, press `e` on the
  Eagle OS entry, append `systemd.unit=rescue.target` (or `single`) to the
  `linux` line, and boot with Ctrl-X or F10. You can also boot a Linux
  rescue medium and chroot into the installed system (see
  [Recovery and uninstalling](#recovery-and-uninstalling)).
- **Mouse seems stuck in a virtual machine:** the virtual mouse is
  probably in relative/PS2 mode. Enable USB tablet (absolute pointing)
  support in the VM settings, or add a PS/2 mouse, then reboot the guest.
  Give the VM at least 2 GB RAM and 2 vCPUs.
- **No Wi-Fi networks:** check that the adapter is detected (`lspci -nnk`,
  `ip link`) and whether the kernel asked for missing firmware
  (`dmesg | grep -i firmware`). Install the matching firmware package
  from Debian `non-free-firmware` if needed.
- **Checksum mismatch:** the ISO is corrupt or incomplete.
  Re-download the `iso` artifact and re-verify before writing the stick.
- **USB stick does not boot:** re-check the checksum, write mode (DD
  mode for Rufus), boot order in the firmware boot menu, UEFI-versus-BIOS
  entry, and that Secure Boot is disabled.
- **Secure Boot rejection:** expected with the unsigned custom kernel.
  Disable Secure Boot in firmware setup (or use Setup Mode/CSM as
  appropriate); do not search for a signed image for this release.
- **Installer cancelled and the machine powered off:** expected. Back
  returns to the previous question; exiting from the first screen (or
  declining an existing-installation warning) shows "Installation
  cancelled" and powers the machine off - there is no desktop to fall
  back to on the boot medium. Start the machine again with the install
  medium attached to restart the installer.
- **Installation failed:** the installer shows the log at
  `/var/log/eagle-installer.log`, copies it to the target when the target
  is mounted, unmounts the target, and powers the machine off. Check the
  log for the failing step, fix the cause (disk, partition, ESP), and
  start the machine again with the install medium.
- **After installation the machine returns to the installer menu (VM
  reboot loop):** the VM is still booting the ISO/CD-ROM ahead of the
  hard disk. GRUB on the ISO detects the installer's
  `/etc/eagle-os/installed` marker, hides the menu and starts **Boot
  installed Eagle OS** automatically after a 2-second delay on both
  BIOS and UEFI; hold Esc during that delay to show the text menu and
  choose it yourself. Detaching the ISO and moving the hard disk above
  the CD/DVD drive in the VM boot order gives the most direct boot. If
  you see "Eagle OS is already installed", do not continue - power off,
  detach the ISO, and start the VM again. See
  [TROUBLESHOOTING.md](TROUBLESHOOTING.md#after-installation-the-machine-returns-to-the-installer-menu).
- **Installer cannot see the disk:** switch firmware storage settings
  from RAID / Intel RST mode to AHCI/NVMe mode if they are set that way,
  then boot the install medium again and retry the installation. A disk
  in RAID mode is not visible as a plain block device to the installer.
- **Low memory:** 2 GB is the minimum; 4 GB is noticeably more
  comfortable. Use a fast USB 3 stick so the installer copy step is
  quicker, and run heavy upgrades on the installed system rather than
  expecting the boot medium to do other work.

## Recovery and uninstalling

If the installed system will not boot, boot any Linux rescue medium
(not the Eagle OS install medium, which only runs the installer), open a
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
`sudo umount -R /mnt`, remove the rescue medium, and reboot. If an
installation failed, the installer points you to its log at
`/var/log/eagle-installer.log`.

To remove Eagle OS, boot any other installation or recovery medium,
back up anything you still need from the Eagle OS partitions **first**,
then delete or reformat those partitions with that medium's tools. The
USB stick is unaffected by installation: re-writing it (or simply
reformatting it in another operating system) removes the install image
from the stick.

## Keyboard, locale, and time zone

The installer asks for these and applies them to the installed system:

| Setting | Installer choices |
| --- | --- |
| Language / locale | English |
| Keyboard layout | `us`, `gb`, `de`, `fr`, `es`, `it`, `ru`, `tr`, `ir` |
| Time zone | UTC, Asia/Tehran, Europe/London, Europe/Berlin, Europe/Paris, Europe/Madrid, Europe/Rome, Europe/Moscow, Europe/Istanbul, America/New_York, America/Chicago, America/Denver, America/Los_Angeles, Asia/Tokyo, Australia/Sydney |
| Hostname | Your choice at the hostname prompt |
| Domain | Optional; blank for none |

Change them later in XFCE Settings, or from the command line on the
installed system:

```bash
sudo dpkg-reconfigure keyboard-configuration
sudo dpkg-reconfigure tzdata
sudo update-locale LANG=en_US.UTF-8
```

Adjust the locale argument to the language you actually want.

See also: [README](../README.md),
[TROUBLESHOOTING.md](TROUBLESHOOTING.md),
[SECURITY_TOOLS.md](SECURITY_TOOLS.md),
[BUILD.md](BUILD.md), [RELEASE_NOTES.md](RELEASE_NOTES.md)
