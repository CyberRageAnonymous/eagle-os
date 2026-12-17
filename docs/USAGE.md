# Eagle OS 1.0 "Genesis" - usage guide

Eagle OS 1.0 "Genesis" is an install-only operating system based on
Debian 13 (trixie). It provides an XFCE desktop, a custom
`6.12.121-eagle` kernel, a guided terminal installer, and a broad
penetration-testing and forensics toolkit. It is intended for people who
want a ready-to-use Debian desktop on modest hardware, and for security
practitioners who want their tools available on an installed system.

The ISO never boots a live desktop. Its first boot screen always stays
visible for 30 seconds and offers **Install Eagle OS** as the default
entry; if you do nothing, the installer starts automatically. The
filesystem on the boot medium exists only internally to run the text
(whiptail) installer - the live account is locked and LightDM is
disabled on the boot medium, so there is no live login to sign into.
The installer applies your language (English), keyboard layout, and
time zone choices to the installed system.

The installer detects whether it is running in a virtual machine
(VirtualBox, VMware, QEMU/KVM, Hyper-V, Xen) or on physical hardware
and shows that environment, the boot medium, and the target disk
identity on the welcome, target-disk, confirmation, and summary
screens. When an Eagle OS installation already exists, the UEFI boot
menu defaults to **Boot installed Eagle OS** after the timeout, and the
installer warns before overwriting an existing installation.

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
| Disk (for installation) | At least 10 GiB for existing-partition mode; a whole disk for Guided (erase) mode |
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
installed system. There is no signed kernel or signed boot chain in
this release, and release signing is not yet implemented.

## Download and verify

The hybrid BIOS/UEFI ISO is about 2.3-2.6 GiB, which is larger than
GitHub's 2 GiB release-asset limit, so it is **not** a GitHub Release
asset. There is no release page for it. Every successful build of the
"Build Eagle OS" workflow publishes the image as a GitHub Actions
artifact; the website's download manifest is updated only for builds the
owner approves with the **Publish approved build** workflow:

- Workflow:
  https://github.com/CyberRageAnonymous/eagle-os/actions/workflows/build.yml
- Artifact: `iso` (a zip containing `eagle-os-1.0-amd64.hybrid.iso` and
  `eagle-os-1.0-amd64.hybrid.iso.sha256`); retained for 30 days.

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
sha256sum -c eagle-os-1.0-amd64.hybrid.iso.sha256
```

The command must print `OK` for `eagle-os-1.0-amd64.hybrid.iso`. If it
reports a missing or mismatching file, the download is incomplete or
corrupted: download the artifact again.

Windows (`cmd.exe`, after unzipping the artifact):

```bat
certutil -hashfile eagle-os-1.0-amd64.hybrid.iso SHA256
```

Compare the printed hash with the value in
`eagle-os-1.0-amd64.hybrid.iso.sha256`. They must match exactly. If they
do not, do not write the image; download the artifact again.

## Create the USB stick

Writing the image overwrites the whole USB stick. Back up anything on it
first. You need a stick of 8 GB or larger; the ISO is about 2.3-2.6 GiB.

### balenaEtcher (recommended GUI, all platforms)

1. Install balenaEtcher from https://www.balena.io/etcher/
2. Choose "Flash from file" and select
   `eagle-os-1.0-amd64.hybrid.iso`.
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
4. The Eagle OS first boot screen appears and stays visible for
   30 seconds. Press Enter to start the installer immediately, or do
   nothing and the installer starts automatically when the timeout
   expires.

### Boot menu entries

The BIOS (isolinux) and UEFI (GRUB) first boot screens offer
**Install Eagle OS** as the default entry. There are no live-session
entries, no "Try Eagle OS" entry, and no "safe graphics" entry, because
the medium boots straight into the installer. Selecting **Install Eagle
OS**, or letting the 30 seconds run out, starts the text installer.
There is no live desktop and no login on the boot medium.

Both menus also offer installed-system entries. On UEFI, GRUB searches
for the `/etc/eagle-os/installed` marker that the installer writes on
the target after installing GRUB; when it is found, **Boot installed
Eagle OS** becomes the default after the 30-second timeout, while
**Install Eagle OS** remains selectable. On BIOS, isolinux cannot test
files at boot, so **Install Eagle OS** stays the default and you pick an
installed-system entry manually (or boot the hard disk normally after
removing the stick).

| Menu | Entry | What it does |
| --- | --- | --- |
| BIOS (isolinux) | **Install Eagle OS** | Default. Runs the text installer. |
| BIOS (isolinux) | **Boot installed Eagle OS (first hard disk)** | Boots from the first hard disk (`localboot 0x80`) instead of the stick. |
| BIOS (isolinux) | **Boot installed Eagle OS (next BIOS boot device)** | Hands over to the next device in the BIOS boot order (`localboot -1`) if the first entry loops. |
| BIOS (isolinux) | **Utilities > Hardware Detection Tool** | Hardware detection utility. |
| UEFI (GRUB) | **Install Eagle OS** | Default when no installation is found; runs the text installer. |
| UEFI (GRUB) | **Boot installed Eagle OS** | Default after 30 seconds when `/etc/eagle-os/installed` is found; boots the installed system's GRUB configuration. |
| UEFI (GRUB) | **Utilities > UEFI Firmware Settings** | Reboots into the UEFI firmware setup. |
| UEFI (GRUB) | **Utilities > Verify integrity of the boot medium** | Verifies the integrity of the boot medium, then reboots. |

If the screen stays black after the boot menu, the graphics driver may
be the problem. There is no safe-graphics boot entry on this
install-only image; instead, edit the **Install Eagle OS** boot entry
in GRUB (press `e`) to add the `nomodeset` kernel parameter, or press
`Tab` on the BIOS menu to edit the command line and add `nomodeset`, and
boot again.
See the troubleshooting section below.

If nothing boots, work through the steps in
[TROUBLESHOOTING.md](TROUBLESHOOTING.md): checksum, write mode, boot
order, and Secure Boot are the usual causes.

## Installing in a virtual machine

Eagle OS installs normally in VirtualBox, VMware, QEMU/KVM with
virt-manager, Hyper-V, and other x86 hypervisors. Give the VM at least
2 GB RAM, 2 vCPUs, and a virtual hard disk of at least 10 GiB (16 GiB or
more recommended), and attach the ISO to the VM's optical drive.

The installer detects the virtual machine from firmware and CPU
virtualization data and displays it on the welcome, target-disk,
confirmation, and summary screens. A VM is only offered the disks
attached to it, so the host's disks do not appear unless you explicitly
attached or passed them through to the VM. A physical disk passed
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
3. Start the VM again. On UEFI the boot menu detects the installed
   system and defaults to **Boot installed Eagle OS** after the timeout.
   On BIOS choose **Boot installed Eagle OS (first hard disk)**, or
   **Boot installed Eagle OS (next BIOS boot device)** if the first one
   loops. If the VM still boots the installer menu, move the hard disk
   above the CD/DVD drive in the VM's boot order.

If you choose **Reboot now** without detaching the ISO, the VM may boot
the installer medium again. A freshly installed UEFI system is still
picked by the **Boot installed Eagle OS** default; on BIOS the installer
detects the existing installation and warns you instead of silently
installing a second time.

## Install Eagle OS to disk

> **Warning:** installation is destructive. Back up your data first.
> Guided mode erases every partition on the selected disk, and Manual
> mode erases the contents of the selected partition. Do not remove the
> USB stick or power off while the installer runs.

The installer is the only purpose of the boot medium: the filesystem on
the stick exists only internally to run this text (whiptail) installer,
the live account on the medium is locked, and LightDM is disabled
there, so there is no desktop to install from and nothing to log into.
Boot the stick, press Enter at the first boot screen (or wait out the
30 seconds), and the installer starts. It refuses to install onto the
disk that holds the running boot medium. Read each prompt carefully;
the steps, in order, are:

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
   stays locked on the installed system.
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
      partition must be at least 10 GiB and must not be an EFI, BIOS
      boot, Microsoft reserved or swap partition. Other partitions on
      the disk are left in place.
11. **ESP handling (UEFI machines).** The installer handles the EFI
    system partition (ESP) according to the mode you picked:
    - Guided mode: a new 512 MB EFI system partition is created
      automatically on the selected disk.
    - Manual mode: enter an existing `vfat` EFI system partition on the
      selected disk (a candidate is pre-filled). Because that partition
      is kept, the installer asks before replacing its fallback boot
      loader (`EFI/BOOT/BOOTX64.EFI`) - that file may belong to another
      operating system.

    Boot mode follows how the machine booted: if the machine booted in
    UEFI mode, the installed system uses UEFI boot; if it booted in
    legacy BIOS mode, the installed system uses BIOS boot. On a GPT
    disk, BIOS boot needs a 1 MB `ef02` BIOS boot partition; Guided mode
    creates one automatically. In Manual mode on a GPT disk without one,
    GRUB installation will fail - add an `ef02` partition first (for
    example with `gdisk`), or use Guided mode.
12. **Filesystem.** Choose `ext4` (the reliable default) or `btrfs` for
    the root partition.
13. **Installation summary.** Check the summary screen before
    confirming: detected environment, boot medium, language, keyboard
    layout, time zone, hostname, domain, user, root login locked (use
    sudo), disk, mode, filesystem, and boot mode. Then confirm.
    - Guided mode: read the warning (it repeats the detected environment
      and disk identity), confirm, then type the exact device path (for
      example `/dev/sda`) when asked. If the typed path does not match,
      nothing is changed and the installer stops.
    - Manual mode: confirm that the contents of the selected partition
      will be erased (the confirmation also shows the detected
      environment).
14. **Partitioning and formatting.** The installer writes the partition
    table if needed, formats the partitions, and mounts the target
    system.
15. **Copying.** The system is copied to the disk while a progress bar
    runs. This can take several minutes, especially from a slow USB
    stick on a 2 GB machine. Leave the machine alone until it finishes.
16. **Boot loader and cleanup.** The installer:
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
17. **Installation complete.** The installer shows **Power off
    (recommended)**, **Reboot now**, and **Show boot instructions**.
    **Power off** is the default and is the recommended choice: detach
    the USB stick or virtual ISO, then start the machine again. **Show
    boot instructions** lists per-hypervisor ISO detach steps. If you
    choose **Reboot now**, the installer warns that the boot medium must
    be removed first.

Two exits are worth knowing about before you start:

- **Cancelling** any prompt before changes are written shows an
  "Installation cancelled" message and powers the machine off. There is
  no fallback to a desktop on the boot medium; start the machine again
  (with the medium still attached if you are retrying) to retry.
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
   installer boot menu appears anyway, choose **Boot installed Eagle OS**
   on UEFI, or **Boot installed Eagle OS (first hard disk)** (or
   **Boot installed Eagle OS (next BIOS boot device)**) on BIOS. On a VM,
   also check that the hard disk is above the CD/DVD drive in the VM
   boot order.
2. The GRUB menu offers Eagle OS; boot it. The LightDM greeter then
   appears and asks for your password - there is no autologin on the
   installed system. Log in with the username and password you chose
   during installation.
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
  of open applications small. Compressed swap (zram) and an
  out-of-memory guard are configured by default, and 4 GB of RAM is
  noticeably more comfortable.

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
All tools are grouped under **Applications > Eagle Security**.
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
- **Everyday tools:** **Root Terminal** (`sudo -k -i` inside QTerminal;
  it prompts for your user's password), **PowerShell 7** (`pwsh` inside
  QTerminal), **Notepad** (Mousepad) and the usual Xfce utilities are
  in the Whisker menu.

Settings changed on the installed system are saved in your home
directory.

## Troubleshooting

The detailed version of this section is
[TROUBLESHOOTING.md](TROUBLESHOOTING.md). The short answers:

- **Black screen after the boot menu:** there is no safe-graphics boot
  entry on this install-only image. Edit the **Install Eagle OS** entry
  in GRUB to add `nomodeset` to the kernel command line (on BIOS, use
  the equivalent fallback option the boot menu offers) and boot again.
  If the installed system reaches the desktop but boots to a black
  screen afterwards, add `nomodeset` to `GRUB_CMDLINE_LINUX_DEFAULT` in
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
- **Checksum mismatch:** the ISO is corrupt or incomplete.
  Re-download the `iso` artifact and re-verify before writing the stick.
- **USB stick does not boot:** re-check the checksum, write mode (DD
  mode for Rufus), boot order in the firmware boot menu, UEFI-versus-BIOS
  entry, and that Secure Boot is disabled.
- **Secure Boot rejection:** expected with the unsigned custom kernel.
  Disable Secure Boot in firmware setup (or use Setup Mode/CSM as
  appropriate); do not search for a signed image for this release.
- **Installer cancelled and the machine powered off:** expected.
  Cancelling any prompt before changes are written shows "Installation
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
  hard disk. Detach the ISO from the VM's optical drive, then start the
  VM again. On UEFI, **Boot installed Eagle OS** becomes the default
  when the installer's `/etc/eagle-os/installed` marker is found; on
  BIOS choose **Boot installed Eagle OS (first hard disk)** or **Boot
  installed Eagle OS (next BIOS boot device)**. If you see "Eagle OS is
  already installed", do not continue - power off, detach the ISO, and
  start the VM again. See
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
