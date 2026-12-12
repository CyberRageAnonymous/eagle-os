# Usage

This guide assumes you have written the ISO to a USB stick. See the
[README](../README.md) for download and write instructions, and
[TROUBLESHOOTING.md](TROUBLESHOOTING.md) if something goes wrong.

## Boot menu

The hybrid ISO shows a simple text menu. Two live entries are available:

| Entry | When to use it |
| --- | --- |
| **Eagle OS Live** | Normal boot. Adds `quiet splash` for a clean Plymouth splash. |
| **Eagle OS Live (fail-safe mode)** | Graphics or boot problems. Adds `nomodeset`, `nosmp`, `nolapic`, `noapic`, `vga=normal` and related options. |

Both entries use the same live system; only the kernel command line differs.
The parameters are set at image build time by `--bootappend-live` and
`--bootappend-live-failsafe` (see [ARCHITECTURE.md](ARCHITECTURE.md)).

## Live session

- The session uses the standard live-config defaults: user `user`, password
  `live`. This account exists only for the live session.
- `sudo` for the live user needs no password: the image installs
  `/etc/sudoers.d/eagle-live` with `NOPASSWD: ALL`. This rule is removed when
  you install to disk.
- The desktop is XFCE. The **Install Eagle OS** shortcut is on the desktop and
  in the applications menu.
- Open a terminal and run `eagle-info` for a summary of the OS, kernel, uptime,
  CPU, memory, disk, session and network addresses.
- The live system runs from the squashfs on the USB stick with an overlay.
  Changes are discarded on reboot; there is no persistence layer.

### Networking

NetworkManager is enabled in the live session and on the installed system.

1. Click the NetworkManager icon in the XFCE panel (top right).
2. Turn Wi-Fi on if it is off, then select your network.
3. Enter the passphrase and wait for the connected state.

From a terminal:

```bash
nmcli dev wifi list
nmcli dev wifi connect "YOUR-SSID" password "YOUR-PASSWORD"
```

The image includes common firmware (`firmware-iwlwifi`, `firmware-realtek`,
`firmware-atheros`, `firmware-brcm80211`). If no networks appear, see
[TROUBLESHOOTING.md](TROUBLESHOOTING.md).

## Installing to disk

Start **Install Eagle OS** from the desktop, or run:

```bash
sudo eagle-installer
```

The tool is a `whiptail` (terminal) installer. It is destructive: read every
question, back up your data first, and do not remove the USB stick or power off
while it runs. It refuses to install onto the disk that holds the running live
medium.

### Common steps

1. A welcome screen asks you to confirm that you backed up your data.
2. Select the target disk from the list (`/dev/sda`, `/dev/nvme0n1`, ...).
   Loop, zram, optical and RAM devices are hidden.
3. Choose an installation mode: erase the whole disk, or use an existing
   partition as `/`.
4. Choose a boot mode when the machine booted in UEFI: create a new EFI system
   partition (erase mode) or reuse an existing vfat one (partition mode). If
   the machine booted in BIOS mode, the installed system uses BIOS boot.
5. Choose the root filesystem: `ext4` (recommended) or `btrfs`.
6. The installer formats the target, copies the live system, writes `/etc/fstab`
   by UUID, installs GRUB, sets the hostname, creates your user and offers to
   reboot.

### Erase-disk flow

1. Pick **erase the whole disk and install Eagle OS**.
2. Read the warning. Confirm with Yes, then type the exact device path (for
   example `/dev/sda`) when asked for the final confirmation. A mismatch
   cancels safely.
3. Answer the boot-mode question: in UEFI mode the installer creates a 512 MB
   EFI system partition; in BIOS mode it creates a 1 MB BIOS boot partition.
4. Pick `ext4` or `btrfs`. The installer writes a fresh GPT with `sgdisk`,
   creates the boot partition and a root partition labeled `eagle-root`, then
   formats them.
5. Wait while the system is copied with `rsync`, then let GRUB installation and
   the final configuration finish.
6. Choose whether to reboot now. Remove the USB stick when your firmware asks
   you to.

### Existing-partition flow

1. Pick **use an existing partition as /**.
2. Select the partition to use for `/`. Its contents will be erased; confirm.
3. If the machine booted in UEFI, choose whether to install UEFI boot and enter
   an existing vfat EFI system partition (a candidate is pre-filled). Answering
   no installs BIOS boot instead.
4. Pick `ext4` or `btrfs`; the selected root partition is formatted. No new
   partition table is written and other partitions are left in place.
5. The remaining steps (copy, fstab by UUID, user, GRUB, reboot) are the same as
   in the erase flow.

**BIOS boot caveat:** on a GPT disk, `grub-install --target=i386-pc` needs a
1 MB `ef02` BIOS boot partition. Erase mode creates one for you. If you use an
existing GPT disk in partition mode without one, GRUB installation fails; add
an `ef02` partition with `gdisk` first, or use erase mode.

Installing next to another operating system is done at your own risk; the
installer does not configure dual-boot menu entries for other systems.

### User creation and bootloader

The installer asks for a hostname (default `eagle-os`), a username (default
`user`) and a password twice. It removes the live account if it has the same
name, creates the new user with a home directory in the `sudo` group, locks the
root password, and removes any other leftover `user` account. It then writes
`/etc/default/grub` and runs:

- UEFI: `grub-install --target=x86_64-efi --efi-directory=/boot/efi
  --bootloader-id="Eagle OS" --removable`
- BIOS: `grub-install --target=i386-pc <disk>`

followed by `update-grub` in both cases. All output is appended to
`/var/log/eagle-installer.log`, which is displayed in a text box on failure.

## First boot after install

- Remove the USB stick and boot from the disk you installed to.
- The GRUB menu offers Eagle OS with the default command line `quiet splash`.
- Log in with the username and password you chose during installation. That
  user is in the `sudo` group, so `sudo` prompts for that user's password.
- The live-only `NOPASSWD` sudoers rule, live state and machine-id are removed
  by the installer, so the installed system does not inherit passwordless
  sudo or autologin.
- Live-boot packages are purged (best effort), so the installed system boots
  from its own disk rather than the live medium.
- Set your own locale, keyboard layout and timezone in Settings if the defaults
  do not match your region.

## XFCE customization

- Appearance: use **Settings -> Appearance** for themes and icons. The image
  ships Arc Dark and Papirus Dark as defaults.
- Desktop: right-click the desktop for **Desktop Settings**; the wallpaper
  comes from `/usr/share/backgrounds/eagle/eagle-wallpaper.png`.
- Panel and whisker menu: right-click the panel; XFCE's Whisker menu plugin is
  installed.
- Default applications are set in `mimeapps.list` (text editor Mousepad, image
  viewer Ristretto, media player mpv, PDF viewer Evince). Change them under
  **Settings -> Default Applications**.
- Terminal: `xfce4-terminal` uses the shipped `terminalrc` defaults; edit its
  preferences from the terminal menu.
- Keyboard shortcuts, window manager and session settings live under
  **Settings -> Window Manager** and **Settings -> Keyboard**.

Settings you change while logged in are saved in your user's home directory;
live-session changes are lost on reboot because there is no persistence.

## Security tools

Eagle OS ships a broad, Kali-style toolkit rather than a bare Debian desktop.
It covers the main penetration-testing and forensics categories:

| Category | Examples |
| --- | --- |
| Recon and scanning | `nmap`, `masscan`, `arp-scan`, `hping3`, `dnsrecon` |
| Web testing | `nikto`, `sqlmap`, `gobuster`, `ffuf`, `whatweb` |
| Sniffing and MITM | `tcpdump`, `tshark`, `dsniff`, `bettercap`, `ettercap-text-only` |
| Wireless | `aircrack-ng`, `reaver`, `hcxdumptool`, `hcxtools`, `macchanger` |
| Passwords | `hashcat`, `john`, `hydra`, `medusa`, `crunch` |
| Exploitation | `metasploit-framework` |
| Forensics and RE | `sleuthkit`, `testdisk`, `binwalk`, `rkhunter`, `lynis`, `gdb`, `apktool` |
| Anonymity | `tor`, `torsocks`, `proxychains4`, `openvpn`, `wireguard-tools` |

Metasploit comes from a strictly pinned Kali source; the rest of the list is
Debian trixie. The full table, repository policy and legal notes are in
[SECURITY_TOOLS.md](SECURITY_TOOLS.md).

You can add more packages on a running system:

```bash
sudo apt-get update
sudo apt-get install <package>
```

For a permanent custom image, add a `packages-security.list.chroot` entry (or a
new `packages-*.list.chroot` file) under `config/live-build/` with one package
name per line and rebuild the ISO; `build.sh` automatically copies all
`packages*.list.chroot` files into the build.

## Updating the system

Updates are a manual task on the installed system (apt daily timers are disabled
in the image, and there is no automatic-update service):

```bash
sudo apt-get update
sudo apt-get upgrade
```

You can also use `sudo apt full-upgrade` for dependency-changing upgrades.
Debian kernel packages from the archive are separate from this project's custom
`-eagle` kernel; a new custom kernel requires a repository build (see
[BUILD.md](BUILD.md)). Because the kernel is unsigned, keep Secure Boot
disabled when installing third-party drivers such as NVIDIA's.

## Persistence

Persistence is **not implemented**. The live system boots from a read-only
squashfs with an overlay; documents, package installs and settings made in the
live session disappear on reboot. Install to disk to keep changes.

## Recovery with the live medium

If the installed system will not boot:

1. Boot the Eagle OS live USB and open a terminal.
2. Find the root partition with `lsblk` or `sudo blkid`.
3. Mount it and enter it:

```bash
sudo mount /dev/sdX2 /mnt
sudo mount /dev/sdX1 /mnt/boot/efi   # UEFI only, adjust device names
sudo mount --rbind /dev /mnt/dev
sudo mount --rbind /proc /mnt/proc
sudo mount --rbind /sys /mnt/sys
sudo chroot /mnt /bin/bash
```

4. Inside the chroot you can run `apt`, reinstall GRUB (`grub-install ...`
   followed by `update-grub`), edit `/etc/default/grub`, or reset a password
   with `passwd <user>`.
5. Exit the chroot, unmount with `sudo umount -R /mnt`, and reboot.

Check `/var/log/eagle-installer.log` on the installed disk (mount it as above)
to review how the system was installed.

## Keyboard, locale and timezone

Live and installed systems default to:

| Setting | Default |
| --- | --- |
| Locale | `en_US.UTF-8` |
| Keyboard layout | `us` (pc105) |
| Timezone | `UTC` |
| Hostname | `eagle-os` (change during installation) |

Change them in XFCE Settings, or from the command line:

```bash
sudo dpkg-reconfigure keyboard-configuration
sudo dpkg-reconfigure tzdata
sudo update-locale LANG=en_US.UTF-8
```
