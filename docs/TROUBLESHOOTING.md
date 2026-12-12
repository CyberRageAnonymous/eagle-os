# Troubleshooting

FAQ-style answers for common problems. Build-specific failures are covered in
[BUILD.md](BUILD.md); normal procedures are in [USAGE.md](USAGE.md).

## The system does not boot from the USB stick

Check these in order:

1. **Secure Boot.** The custom kernel is unsigned. If the firmware refuses the
   image, disable Secure Boot in the UEFI setup and try again. Shim and signed
   GRUB are included, but the kernel itself is not signed.
2. **Wrong write mode.** The image is a hybrid ISO. It must be written in DD /
   image mode, not as a single file copied onto an existing filesystem. With
   Rufus, choose DD mode; with balenaEtcher or GNOME Disks, write the whole
   image. A plain `cp iso /dev/sdX` is equivalent to `dd`.
3. **Bad checksum.** Re-download and verify before writing:

```bash
sha256sum -c eagle-os-1.0-amd64.hybrid.iso.sha256
```

4. **Wrong device.** Confirm the USB device with `lsblk` before running `dd`;
   writing to the wrong disk can destroy data.
5. **Boot order.** Use the firmware boot menu (often F12, F8, Esc) and select
   the USB device in the mode matching how you wrote it (UEFI or legacy BIOS).

## Black screen after GRUB

The open-source graphics drivers may not support your hardware. Reboot and
select the **Live (fail-safe)** entry. It adds `nomodeset`, `nosmp`,
`nolapic`, `noapic` and `vga=normal`, which usually gets you to a text or
basic-graphics desktop.

For a persistent fix after installation, edit `/etc/default/grub`, add
`nomodeset` to `GRUB_CMDLINE_LINUX_DEFAULT`, and run `sudo update-grub`.

## No Wi-Fi or no networks are shown

- Make sure Wi-Fi is enabled in the NetworkManager panel.
- The image includes `firmware-iwlwifi`, `firmware-realtek`,
  `firmware-atheros` and `firmware-brcm80211`. Some newer or unusual adapters
  need firmware from Debian's `non-free-firmware` archive; install it with
  `sudo apt-get update` and `sudo apt-get install firmware-linux-nonfree`.
- Check that the adapter is detected: `lspci -nnk | grep -iA3 network` and
  `ip link`.
- From the terminal, list and connect with
  `nmcli dev wifi list` and
  `nmcli dev wifi connect "SSID" password "PASSWORD"`.

## The installer fails

The installer writes everything to `/var/log/eagle-installer.log`. On failure
it shows that log in a text box. Read the last lines to find the failing step.

Common causes:

- **Mounted partitions.** Partitions that are mounted (including by another
  installer or file manager) cannot be formatted. Unmount them first and
  re-run `sudo eagle-installer`.
- **Disk too small.** The live system needs several gigabytes for the root
  filesystem plus, in UEFI mode, a 512 MB EFI system partition. Use a larger
  disk and check sizes with `lsblk`.
- **UEFI vs BIOS mismatch.** The installer decides based on
  `/sys/firmware/efi`. If you installed UEFI boot but the firmware is in legacy
  mode (or vice versa), boot in the matching mode, or reinstall using the
  other option when asked about the boot mode.
- **Target is the live medium.** The installer refuses the disk that holds the
  running live system by design. Choose a different disk.
- **Missing tools.** The installer requires `whiptail`, `sgdisk`, `rsync`,
  `mkfs.ext4`, `chroot`, `blkid`, `partprobe` and related tools; a custom image
  missing them cannot install. These are present in the standard ISO.

If it fails partway through, the EXIT trap unmounts `/target`. Reboot into the
live session and try again after fixing the cause.

## Plymouth splash does not appear

- Plymouth is shown at boot, not in the live desktop. If you see text instead,
  check `/etc/default/grub` for `quiet splash`. Removing `quiet` shows boot
  messages.
- The fail-safe entry disables modesetting, which can prevent graphical
  splash rendering. Use the normal Live entry.
- The theme is installed at `/usr/share/plymouth/themes/eagle` and set as the
  default by a chroot hook. Verify with `plymouth-set-default-theme` inside the
  image or on the installed system.
- Some virtual machines and headless QEMU boots fall back to the serial
  console, so the splash is not visible there; this is expected.

## Wrong timezone, locale or keyboard layout

The defaults are `en_US.UTF-8`, `us` and `UTC`. To change them on an installed
system:

```bash
sudo dpkg-reconfigure tzdata
sudo dpkg-reconfigure keyboard-configuration
sudo update-locale LANG=en_US.UTF-8
```

Log out and back in (or reboot) for the changes to apply. In the live session
these settings are set at boot by live-config; changing them only affects the
current session.

## How do I verify the ISO and join split parts?

Large releases are split into numbered parts. Join them in the same directory:

```bash
cat eagle-os-1.0-amd64.hybrid.iso.part-* > eagle-os-1.0-amd64.hybrid.iso
sha256sum -c eagle-os-1.0-amd64.hybrid.iso.sha256
```

The `.sha256` file is attached to the release. `sha256sum -c` must print `OK`;
if it fails, re-download all parts. Write the joined ISO in DD mode (see
above).

## How do I report an issue?

Open an issue at:

```
https://github.com/CyberRageAnonymous/eagle-os/issues
```

Include the ISO version, the hardware (CPU, GPU, disk controller) and the exact
steps to reproduce. For installation problems, attach the relevant tail of
`/var/log/eagle-installer.log`; for boot problems, describe the boot menu entry
used and whether Secure Boot is enabled. For build problems, include the CI run
URL or the local command and its output.
