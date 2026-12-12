# Usage

This guide assumes you have written the ISO to a USB stick. See the
[README](../README.md) for download and write instructions, and
[TROUBLESHOOTING.md](TROUBLESHOOTING.md) if something goes wrong.

## Boot menu

The hybrid ISO shows a simple text menu. Two live entries are available:

| Entry | When to use it |
| --- | --- |
| **18 & 19 OS Live** | Normal boot. Adds `quiet splash` for a clean plymouth splash. |
| **Live (fail-safe)** | Graphics or boot problems. Adds `nomodeset`, `nosmp`, `nolapic`, `noapic`, `vga=normal` and related options. |

Both entries use the same live system. The fail-safe entry only changes the
kernel command line. Boot parameters are set at image build time by
`--bootappend-live` and `--bootappend-live-failsafe` (see
[ARCHITECTURE.md](ARCHITECTURE.md)).

## Live session basics

- The session logs in as user `user`; the password is `live`.
- `sudo` for the live user needs no password (a `NOPASSWD` sudoers rule is
  installed). Older documentation mentioned `live` as the sudo password.
- The desktop is XFCE. The installer shortcut is on the desktop and in the
  applications menu as **Install 18 & 19 OS**.
- Open a terminal and run `18-19-info` for a summary of the OS, kernel, uptime,
  CPU, memory, disk, session and network addresses.
- The live system runs from the squashfs on the USB stick with an overlay;
  changes made in the live session are not kept unless you install to disk.
- Source code and documentation are at
  `https://github.com/CyberRageAnonymous/18-19-os`.

## Connecting Wi-Fi

NetworkManager is enabled. In the live session or after installation:

1. Click the NetworkManager icon in the XFCE panel (top right).
2. Turn Wi-Fi on if it is off, then select your network.
3. Enter the passphrase and wait for the connected state.

From a terminal you can use:

```bash
nmcli dev wifi list
nmcli dev wifi connect "YOUR-SSID" password "YOUR-PASSWORD"
```

If no networks appear, check that firmware for your adapter is present; the
image ships common `firmware-iwlwifi`, `firmware-realtek`, `firmware-atheros`
and `firmware-brcm80211` packages. See
[TROUBLESHOOTING.md](TROUBLESHOOTING.md).

## Installing to disk

Start **Install 18 & 19 OS** from the desktop, or run:

```bash
sudo 18-19-installer
```

The tool is a `whiptail` (terminal) installer. It is destructive: read every
question. Back up your data first, and do not remove the USB stick or power off
while it runs. It refuses to install onto the disk that holds the running live
medium.

### Common steps

1. A welcome screen asks you to confirm that you backed up your data.
2. Select the target disk from the list (`/dev/sda`, `/dev/nvme0n1`, ...).
3. Choose an installation mode (erase whole disk, or use an existing partition).
4. Choose a boot mode if running in UEFI: create a new EFI system partition
   (erase mode) or reuse an existing one (partition mode). In BIOS mode the
   installer uses a small BIOS boot partition.
5. Choose the root filesystem: `ext4` (recommended) or `btrfs`.
6. The installer formats the disk, copies the live system, writes `/etc/fstab`
   by UUID, installs GRUB, sets the hostname, creates your user and offers to
   reboot.

### Erase-disk flow

1. Pick **erase the whole disk and install 18 & 19 OS**.
2. Read the warning. Confirm with Yes, then type the exact device path (for
   example `/dev/sda`) when asked for the final confirmation. A mismatch
   cancels safely.
3. Answer the boot-mode question (UEFI creates a 512 MB EFI system partition;
   BIOS creates a 1 MB BIOS boot partition).
4. Pick `ext4` or `btrfs`. The installer creates a fresh GPT with `sgdisk`, a
   boot partition and a root partition labeled `18-19-root`.
5. Wait while the system is copied with `rsync`, then let GRUB installation and
   the final configuration finish.
6. Choose whether to reboot now. Remove the USB stick when prompted by your
   firmware to do so.

### Existing-partition flow

1. Pick **use an existing partition as /**.
2. Select the partition to use for `/`. Its contents will be erased; confirm.
3. If the machine booted in UEFI, choose whether to install UEFI boot and enter
   an existing vfat EFI system partition (a candidate is pre-filled). If you
   answer no, the installed system boots in BIOS mode.
4. Pick `ext4` or `btrfs`; the selected root partition is formatted. No new
   partition table is written and other partitions are left in place.
5. The remaining steps (copy, fstab by UUID, user, GRUB, reboot) are the same
   as in the erase flow.

Installing next to another operating system is done at your own risk; the
installer does not configure dual-boot menu entries for other systems.

### Installer log

All installer output is written to `/var/log/18-19-installer.log`. On a failure
the installer displays this log in a text box. You can also read it from a
terminal in the live session.

## First boot after install

- Remove the USB stick and let the machine boot from the disk you installed to.
- The GRUB menu offers 18 & 19 OS. The boot command line defaults to
  `quiet splash`.
- Log in with the username and password you chose in the installer. That user
  is a member of the `sudo` group, so `sudo` works with that user's password.
- Note: the live sudoers rule (`NOPASSWD` for user `user`) is copied with the
  system. If you named the first user `user`, sudo will not prompt for a
  password; edit `/etc/sudoers.d/18-19-live` if you want password prompts.
- Live-boot packages are purged by the installer, so the installed system boots
  from its own disk rather than the live medium.
- Set your own locale, keyboard layout and timezone in Settings if the defaults
  do not match your region.

## Updating the system

Updates are a manual task on the installed system:

```bash
sudo apt-get update
sudo apt-get upgrade
```

You can also use `apt full-upgrade` for dependency-changing upgrades. Kernel
updates come from this repository's own build; Debian kernel packages in the
archive are separate from the custom `-18-19` kernel.

## Installing NVIDIA drivers

Proprietary NVIDIA drivers are not preinstalled. On an installed system:

```bash
sudo apt-get update
sudo apt-get install -y firmware-linux-nonfree nvidia-driver
sudo reboot
```

The exact package name may vary by Debian release; search with
`apt search nvidia-driver` if needed. Because the custom kernel is unsigned,
keep Secure Boot disabled. If the driver build needs kernel headers, install
the matching `linux-headers-*` package from `out/kernel` or build them with the
repository's kernel script.

## Changing the default kernel command line

For the installed system, edit `/etc/default/grub`:

```bash
sudo nano /etc/default/grub
```

Change `GRUB_CMDLINE_LINUX_DEFAULT` (for example remove `quiet splash` to see
boot messages, or add `nomodeset`), then rebuild the menu:

```bash
sudo update-grub
```

For the live ISO, the command line is baked in at build time; change the
`--bootappend-live` options in `config/live-build/build.sh` and rebuild the
image (see [BUILD.md](BUILD.md)).

## Creating a new user

The installer already creates the first user. To add another one:

```bash
sudo adduser alice
sudo usermod -aG sudo alice
```

Replace `alice` with your preferred name. The `sudo` group grants administrative
rights. Remove a user with `sudo deluser --remove-home alice`.

## Recovery with the live medium

If the installed system will not boot:

1. Boot the 18 & 19 OS live USB and open a terminal.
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

4. Inside the chroot you can run `apt`, reinstall GRUB
   (`grub-install ...` followed by `update-grub`), edit `/etc/default/grub`, or
   reset a password with `passwd <user>`.
5. Exit the chroot, unmount with `sudo umount -R /mnt`, and reboot.

Check `/var/log/18-19-installer.log` on the installed disk (mount it as above)
to review how the system was installed.

## Keyboard, locale and timezone

Live and installed systems default to:

| Setting | Default |
| --- | --- |
| Locale | `en_US.UTF-8` |
| Keyboard layout | `us` |
| Timezone | `UTC` |
| Hostname | `18-19-os` (change during installation) |

Change them in XFCE Settings, or from the command line:

```bash
sudo dpkg-reconfigure keyboard-configuration
sudo dpkg-reconfigure tzdata
sudo update-locale LANG=en_US.UTF-8
```
