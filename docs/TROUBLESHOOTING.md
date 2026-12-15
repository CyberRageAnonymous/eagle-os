# Troubleshooting

Practical answers for common problems with Eagle OS 1.0 "Genesis".
Normal procedures are in [USAGE.md](USAGE.md); build failures are in
[BUILD.md](BUILD.md).

## The system does not boot from the USB stick

Check these in order:

1. **Secure Boot.** The custom kernel is unsigned and Secure Boot is not
   supported in this release. If firmware refuses the image, enter the
   UEFI setup, disable Secure Boot, save, and try again. Do not look for
   a signed variant of this release; there is none.
2. **Checksum.** Verify the joined ISO before writing it (see
   [USAGE.md](USAGE.md#download-and-verify)). If verification fails,
   re-download all `.part-*` files, join them again, and verify again.
3. **Wrong write mode.** The image is a hybrid BIOS/UEFI ISO and must be
   written in DD/image mode with balenaEtcher, `dd`, or Rufus in DD mode
   - not copied as a single file onto an existing filesystem, and not
   written with Rufus in ISO mode.
4. **Wrong target device.** Confirm the USB device with `lsblk` (Linux)
   or `diskutil list` (macOS) before writing. Writing to the wrong disk
   destroys its contents.
5. **Boot order and firmware mode.** Use the firmware boot menu (often
   F12, F11, F8, or Esc) and select the USB stick. On UEFI systems pick
   the entry labelled `UEFI`; on legacy BIOS systems pick the plain USB
   entry. A USB stick written correctly boots in either mode, but only
   through the entry matching the firmware mode.
6. **Slow or unreliable stick.** On a 2 GB machine a slow USB 2.0 stick
   can make boot and the live desktop feel stuck. Use a good USB 3 stick
   in a USB 3 port and give the boot a few minutes before assuming it
   has hung.

## Black screen after the boot menu

Graphics hardware is the usual cause. Reboot and select
**Try Eagle OS (safe graphics)**. It boots the same live system with
fallback graphics options and usually reaches a basic desktop even when
the normal entry does not.

If safe graphics works and you install from there, keep the fallback on
the installed system: edit `/etc/default/grub`, add `nomodeset` to
`GRUB_CMDLINE_LINUX_DEFAULT`, then run:

```bash
sudo update-grub
```

If the console is completely silent, the machine may be outputting to a
different console than the one you are watching. The image already
passes `console=tty0` and `console=ttyS0,115200n8`; headless and serial
setups may need their own console device.

## Mouse stuck or absent in a virtual machine

The guest pointer is probably using relative (PS/2-style) emulation,
which many hypervisors report badly. In the VM settings:

- enable the USB tablet / absolute pointing device (VirtualBox: "USB
  Tablet"; QEMU: `-device usb-tablet`; VMware: absolute pointing), or
- add a PS/2 mouse instead of a USB mouse,

then reboot the guest. Also give the VM at least 2 GB RAM and 2 vCPUs;
below that the live desktop from a virtual USB stick is painful to use.

## No Wi-Fi or no networks are shown

- Make sure Wi-Fi is enabled in the NetworkManager panel icon.
- Check that the adapter is detected at all:

  ```bash
  lspci -nnk | grep -iA3 network
  ip link
  nmcli dev wifi list
  ```

- Check whether firmware is missing: `dmesg | grep -i firmware` lists
  files the kernel asked for but did not find. The image includes
  `firmware-iwlwifi`, `firmware-realtek`, `firmware-atheros`,
  `firmware-brcm80211`, `firmware-linux-nonfree`, and the Intel, AMD,
  and MediaTek graphics/Wi-Fi firmware packages, but unusual adapters
  may need more. Install the specific package the kernel asks for; for
  example:

  ```bash
  sudo apt update
  sudo apt install firmware-misc-nonfree
  ```

  (`firmware-linux-nonfree` is already included.)

- Connect from a terminal with
  `nmcli dev wifi connect "SSID" password "PASSWORD"`.

Missing firmware normally shows up as "no interface", not as a driver
error, so check `dmesg` before reinstalling anything.

## The installer cannot see the target disk

If the disk list does not contain the disk you want to install to:

- Open firmware setup and check the storage mode. Disks presented
  through RAID or Intel RST mode are not visible to the live system as
  plain block devices. Switch storage to AHCI/NVMe mode, save, and boot
  the live USB again.
- Confirm what the live system can see with `lsblk`. If the disk is
  there but the installer is not offered it, make sure it is not the
  disk holding the running live medium: the installer refuses that
  disk by design. Install to a different disk.
- A disk that is completely absent from `lsblk` is a firmware, cable,
  or hardware problem, not an installer setting.

## The installer fails part-way

The installer logs everything to `/var/log/eagle-installer.log` and shows
that log on failure. Read the last lines to find the failing step; if it
fails part-way, the target is unmounted automatically, so reboot into
the live session after fixing the cause and run the installer again.

Common causes:

- **Mounted partitions.** A partition that is mounted cannot be
  formatted. Unmount it (close file-manager windows showing it) and
  re-run `sudo eagle-installer`.
- **Target is the live medium.** Choose a different disk.
- **Disk too small.** The root filesystem needs several GB, plus 512 MB
  for the EFI system partition in UEFI erase mode.
- **UEFI/BIOS mismatch.** Boot mode follows how the machine booted. If
  GRUB ends up installed for the wrong firmware mode, reboot the live
  USB in the intended mode and reinstall.
- **Missing BIOS boot partition.** On a GPT disk, BIOS boot needs a 1 MB
  `ef02` partition. Erase mode creates one. In existing-partition mode
  on a GPT disk without one, add an `ef02` partition with `gdisk` first,
  or use erase mode.
- **Copy interrupted by low memory.** `rsync` copying the live system
  can be slow under memory pressure on a 2 GB machine. Close other
  applications, use a USB 3 stick, and retry.

## Low memory (2 GB systems)

2 GB is the minimum supported amount of RAM; 4 GB is recommended. If the
live desktop or installer is slow:

- Check compressed swap and the OOM guard are active: `zramctl`,
  `swapon --show`, and `systemctl status earlyoom`.
- Close unused applications. The live system keeps changes in RAM, so
  heavy browsing and any package upgrades compete for memory. Do not run
  `apt upgrade` in the live session.
- Use a fast USB 3 stick; the live system runs from it.
- Remove `quiet splash` from the boot command line (edit the entry in
  the boot menu) to see where boot stalls.
- On an installed system, add a disk swap file if you need one; the
  installer does not create one, and zram remains the first swap device.

## Checksum mismatch after joining the parts

`sha256sum -c eagle-os-1.0-amd64.hybrid.iso.sha256` must print `OK`.
If it does not:

- Make sure **all** `.part-*` files from the release were downloaded
  into the same folder; a missing part means a truncated ISO.
- Join the parts in order. On Linux/macOS,
  `cat eagle-os-1.0-amd64.hybrid.iso.part-* > eagle-os-1.0-amd64.hybrid.iso`
  sorts the parts correctly. On Windows, join every part in order with
  `copy /b` (see [USAGE.md](USAGE.md#download-and-verify)), or run the
  supplied `join-eagle-os.bat` / `join-eagle-os.sh` helper.
- If a future release attaches a single ISO instead of parts, follow
  `READ-ME-FIRST.txt` from that release and skip joining.
- Re-download any part that is still corrupt, then re-verify. Do not
  write a stick from an ISO whose checksum does not match.

## The install entry skips the installer

The **Install Eagle OS on this computer** entry adds `eagle.installer=1`
to the kernel command line. The installer is a systemd oneshot unit that
owns tty1 and is ordered before LightDM:

```bash
grep -o 'eagle.installer=1' /proc/cmdline
systemctl status eagle-installer.service
journalctl -b -u eagle-installer.service
```

If the unit is skipped, check `ConditionPathExists=/run/live/medium`; the
installer only runs in a live session. If LightDM started first, confirm
that `/etc/systemd/system/multi-user.target.wants/eagle-installer.service`
exists. Cancelling the installer exits the unit and starts the normal live
desktop, so no reboot is needed to try the live session.

## Boot or shutdown is slow

- See which unit is holding the boot:
  `systemd-analyze blame` and `systemd-analyze critical-chain`.
- Check for failed or repeatedly restarting units: `systemctl --failed`.
- The image masks `systemd-oomd` and relies on `earlyoom` only; check
  `systemctl status earlyoom`. The tune is in `/etc/default/earlyoom`.
- ClamAV signature downloads, ModemManager and the standalone
  wpa_supplicant service are disabled at boot. Start them on demand with
  `sudo systemctl start ModemManager` or
  `sudo systemctl start clamav-freshclam`.
- CUPS is socket-activated; the daemon starts with the first print job.
- Shutdown is bounded by `/etc/systemd/system.conf.d/90-eagle-timeouts.conf`
  (`DefaultTimeoutStopSec=20s`). A service that still takes the full
  timeout is named in `journalctl -b -1` and should be reported.
- For a boot that appears stuck before the desktop, remove `quiet splash`
  from the boot entry to see the last kernel and systemd message.

## Plymouth splash does not appear

- Plymouth is shown at boot, not in the live desktop. Check
  `/etc/default/grub` for `quiet splash`; removing `quiet` shows boot
  messages instead.
- The safe-graphics entry disables modesetting, which can prevent the
  graphical splash. Use **Try Eagle OS (live session)** for the splash.
- The theme is at `/usr/share/plymouth/themes/eagle`; verify with
  `plymouth-set-default-theme`.
- Headless and serial-console boots fall back to text output. That is
  expected, not a failure.

## Firewall and AppArmor checks

On the installed system, confirm the shipped defaults:

```bash
sudo ufw status verbose
sudo aa-status
```

Expected: UFW active with a default-deny incoming policy, and AppArmor
profiles loaded. No SSH server is installed in this release, so there is
no remote-login service to lock down. If a command is missing
(`command not found`), the installed system was not produced from this
image or packages were removed; reinstall them with
`sudo apt update && sudo apt upgrade` only after checking your package
state against a fresh install.

## Wrong time zone, locale, or keyboard layout

Defaults are `en_US.UTF-8`, `us`, and `UTC`. On the installed system:

```bash
sudo dpkg-reconfigure tzdata
sudo dpkg-reconfigure keyboard-configuration
sudo update-locale LANG=en_US.UTF-8
```

Log out and back in (or reboot) for the changes to apply. In the live
session such changes only affect the current session, because changes
are not persistent.

## How do I verify the ISO and join split parts?

See [USAGE.md](USAGE.md#download-and-verify). In short: download every
`.part-*` file plus `eagle-os-1.0-amd64.hybrid.iso.sha256` (and
`READ-ME-FIRST.txt`), join the parts into
`eagle-os-1.0-amd64.hybrid.iso`, then run
`sha256sum -c eagle-os-1.0-amd64.hybrid.iso.sha256` on Linux/macOS or
`certutil -hashfile eagle-os-1.0-amd64.hybrid.iso SHA256` on Windows and
compare with the published hash. Only then write the USB stick.

## Where are the logs?

| Log | Location |
| --- | --- |
| Installer output and failures | `/var/log/eagle-installer.log` |
| Boot problems | Boot the live session and check `journalctl -b` and `dmesg` |
| Kernel boot test in CI | The GitHub Actions run page for the workflow job |
| Kernel build | stdout of `scripts/build-kernel.sh`; manifest in `out/kernel/kernel-build-info.txt` |
| ISO build | stdout of `scripts/docker-build.sh` and `config/live-build/build.sh` |
| QEMU smoke test | `out/smoke-test.log` after `scripts/smoke-test.sh` |

## How do I report an issue?

Open an issue at https://github.com/CyberRageAnonymous/eagle-os/issues

Include the release version, the hardware (CPU, GPU, disk controller,
firmware mode, whether Secure Boot is disabled), and the exact steps to
reproduce. For installation problems, attach the relevant tail of
`/var/log/eagle-installer.log`; for boot problems, name the boot menu
entry used (for example **Try Eagle OS (safe graphics)**). For build
problems, include the CI run URL or the local command and its output.
