# Troubleshooting

FAQ-style answers for common problems. Build-specific failures are covered in
[BUILD.md](BUILD.md); normal procedures are in [USAGE.md](USAGE.md).

## The system does not boot from the USB stick

Check these in order:

1. **Secure Boot.** The custom kernel is unsigned. If the firmware refuses the
   image, disable Secure Boot in the UEFI setup and try again. Shim and signed
   GRUB are included, but the kernel itself is not signed and is not signed by
   this project.
2. **Wrong write mode.** The image is a hybrid ISO. It must be written in DD /
   image mode, not copied as a single file onto an existing filesystem. With
   Rufus, choose DD mode; with balenaEtcher or GNOME Disks, write the whole
   image. `cp iso.iso /dev/sdX` is equivalent to `dd`.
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
select **Eagle OS Live (fail-safe mode)**. It adds `nomodeset`, `nosmp`,
`nolapic`, `noapic` and `vga=normal`, which usually gets you to a text or
basic-graphics desktop.

For a persistent fix after installation, edit `/etc/default/grub`, add
`nomodeset` to `GRUB_CMDLINE_LINUX_DEFAULT`, and run `sudo update-grub`.

If the console is completely silent, append `console=tty0` to the boot command
line in the GRUB editor. The image already includes `console=tty0` and
`console=ttyS0,115200n8`; a headless or serial-only display may need a different
console device.

## No Wi-Fi or no networks are shown

- Make sure Wi-Fi is enabled in the NetworkManager panel.
- The image includes `firmware-iwlwifi`, `firmware-realtek`,
  `firmware-atheros` and `firmware-brcm80211`. Some newer or unusual adapters
  need firmware from Debian's `non-free-firmware` archive; install it with
  `sudo apt-get update` and `sudo apt-get install firmware-linux-nonfree`.
- Check that the adapter is detected: `lspci -nnk | grep -iA3 network` and
  `ip link`.
- From the terminal, list and connect with `nmcli dev wifi list` and
  `nmcli dev wifi connect "SSID" password "PASSWORD"`.

Missing firmware is a common cause of "no interface" rather than a driver bug:
`dmesg | grep -i firmware` reports any files the kernel asked for. The custom
kernel includes the storage, USB, virtio and networking options in
`config/kernel/fragment.config`, but unusual hardware may need a module or
firmware package added on an installed system.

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
  mode (or vice versa), boot in the matching mode, or reinstall using the other
  option when asked about the boot mode.
- **Target is the live medium.** The installer refuses the disk that holds the
  running live system by design. Choose a different disk.
- **Missing tools.** The installer requires `whiptail`, `sgdisk`, `rsync`,
  `mkfs.ext4`, `chroot`, `blkid`, `partprobe` and related tools; a custom image
  missing them cannot install. These are present in the standard ISO.
- **`rsync` exits with status 24.** This means "partial transfer due to
  vanished source files": a file disappeared while the live system was being
  copied (common for runtime files under `/run`, `/proc` or `/tmp`). The
  installer treats it as a failure and shows the log. Check which file is
  reported; if it is only a transient file, re-run the installer. If a real
  file is missing, fix the cause (for example stop a service writing there)
  and retry.
- **Missing BIOS boot partition.** On a GPT disk in BIOS mode, GRUB needs a
  small `ef02` BIOS boot partition. Erase mode creates a 1 MB one. If you used
  an existing GPT disk in partition mode, add an `ef02` partition with `gdisk`
  first or reinstall with erase mode. Otherwise
  `grub-install --target=i386-pc` fails with an embedding-area error.
- **No kernel or initrd in the target.** The installer falls back to copying
  `/run/live/medium/live/vmlinuz*` and `initrd*` if the target `/boot` is
  empty. If those files are absent from the medium, GRUB cannot find a kernel.
  Verify them on the ISO with `isohybrid`/mount or rebuild the image; check
  `out/smoke-test.log` for a kernel panic or missing-initrd message.
- **Not enough memory while copying.** `rsync -aHAX` can be slow or fail under
  memory pressure. See [Low-RAM tuning](#low-ram-tuning) below.

If it fails partway through, the EXIT trap unmounts `/target`. Reboot into the
live session and try again after fixing the cause.

## Low-RAM tuning

The image targets about 2 GB of RAM and ships compressed swap and an OOM guard.
If the live desktop or installer is slow:

- Check that zram is active: `zramctl` and `swapon --show` should list a
  `/dev/zram0` device. The shipped default uses zstd and 50% of RAM.
- Check earlyoom: `systemctl status earlyoom` and
  `journalctl -u earlyoom -b`. It only kills processes when both memory and
  swap are critically low.
- Boot the **fail-safe** entry: it adds `noswap`, `nosmp`, `nolapic`, `noapic`,
  `nomodeset` and `vga=normal`, reducing graphics and SMP overhead.
- Remove `quiet splash` from the boot command line to see where boot stalls.
- Close unused applications; the live system runs from the USB stick and keeps
  changes in RAM, so heavy browsing and package upgrades compete for memory.
- apt daily timers are already disabled in the image. Do not start heavy
  `apt-get upgrade` work in the live session.
- On an installed system with a slow disk, add a disk swap file yourself with
  `fallocate`/`mkswap`/`swapon` and an `/etc/fstab` entry. zram remains the
  first swap device; the installer does not create a disk swap file.

The QEMU smoke test boots with `-m 2048 -smp 2`; the same settings are a useful
baseline for testing a low-RAM machine.

## QEMU smoke test

To check an ISO without hardware:

```bash
bash scripts/smoke-test.sh
```

The script boots `out/eagle-os-*.iso` with `qemu-system-x86_64 -m 2048 -smp 2
-nographic -cdrom ... -boot d -nic user,model=e1000` and waits up to
`BOOT_TIMEOUT` seconds (default 420) for `eagle-os login:`. It fails on a
kernel panic and prints the last 80 log lines on timeout. Output is in
`out/smoke-test.log`. A timeout exit status (124) is expected on success
because QEMU is left running. See [BUILD.md](BUILD.md) for CI details.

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
these settings are applied at boot; changing them only affects the current
session.

## How do I verify the ISO and join split parts?

Large releases are split into numbered parts. Join them in the same directory:

```bash
cat eagle-os-1.0-amd64.hybrid.iso.part-* > eagle-os-1.0-amd64.hybrid.iso
sha256sum -c eagle-os-1.0-amd64.hybrid.iso.sha256
```

The `.sha256` file is attached to the release. `sha256sum -c` must print `OK`;
if it fails, re-download all parts. Write the joined ISO in DD mode (see
above).

## Where are the logs?

| Log | Location |
| --- | --- |
| Installer output and failures | `/var/log/eagle-installer.log` on the live system; the same path on the installed disk after copying |
| QEMU boot / smoke test | `out/smoke-test.log` after `scripts/smoke-test.sh` |
| CI build output | The GitHub Actions run page for the workflow job |
| Kernel build | stdout of `scripts/build-kernel.sh`; manifest in `out/kernel/kernel-build-info.txt` |
| ISO build | stdout of `scripts/docker-build.sh` and `config/live-build/build.sh` |

During an ISO build the script also verifies the squashfs with `unsquashfs
-cat` for `/etc/os-release`, `/etc/hostname` and the Plymouth theme, and warns
if any check fails.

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
