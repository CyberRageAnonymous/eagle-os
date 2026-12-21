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
2. **Checksum.** Verify the ISO before writing it (see
   [USAGE.md](USAGE.md#download-and-verify)). If verification fails,
   re-download the `iso` artifact and verify again.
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
   through the entry matching the firmware mode. In a VM, attach the ISO
   to the virtual optical drive and make sure the optical drive is ahead
   of the hard disk for this first boot.
6. **Slow or unreliable stick.** On a 2 GB machine a slow USB 2.0 stick
   can make boot and the installer feel stuck. Use a good USB 3 stick
   in a USB 3 port and give the boot a few minutes before assuming it
   has hung.

## Black screen after the boot menu

Graphics hardware is the usual cause. There is no separate safe-graphics
entry, so edit the install entry instead:

1. Reboot and, at the GRUB boot menu, highlight **Install Eagle OS**.
2. Press `e` to edit the entry.
3. Append `nomodeset` to the `linux` line (and `vga=normal` if the console
   stays garbled), then boot with Ctrl-X or F10.
4. The text installer should now appear on a basic framebuffer console.

Both BIOS and UEFI use the same plain text GRUB menu, with no graphical
theme and no extra entries. If an installed system is detected the menu
is hidden and the installed system auto-boots after 2 seconds; hold Esc
during those first 2 seconds to show the text menu before editing an
entry.

If the console is completely silent, the machine may be outputting to a
different console than the one you are watching. The image passes
`console=ttyS0,115200n8` first and `console=tty0` last, so the local VGA
console is preferred; it also activates tty1 and sets `consoleblank=0` to
prevent blacking out during long prompts. Plymouth is disabled on the
install medium, so the text installer starts directly on the local
console without a graphical splash handoff. Headless and serial setups
may need their own console device.

If the installer starts but the screen is unreadable, keep `nomodeset` on the
installed system too: edit `/etc/default/grub`, add it to
`GRUB_CMDLINE_LINUX_DEFAULT`, then run:

```bash
sudo update-grub
```

## Mouse stuck or absent in a virtual machine

The installer is text-only, so it does not need a mouse. If the pointer is
stuck or absent after you install and boot the XFCE desktop, the guest is
probably using relative (PS/2-style) emulation, which many hypervisors report
badly. In the VM settings:

- enable the USB tablet / absolute pointing device (VirtualBox: "USB
  Tablet"; QEMU: `-device usb-tablet`; VMware: absolute pointing), or
- add a PS/2 mouse instead of a USB mouse,

then reboot the guest. Also give the VM at least 2 GB RAM and 2 vCPUs.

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

## After installation the machine returns to the installer menu

This is usually a virtual machine that is still booting the ISO ahead of
the hard disk, not a failed installation. Both BIOS and UEFI use the same
GRUB boot menu, which handles it on both firmware types:

- **Marker search on both BIOS and UEFI:** after GRUB is installed, the
  installer writes `/etc/eagle-os/installed` on the target root filesystem
  (labelled `eagle-root`). The ISO's GRUB menu searches for that marker;
  when it is found, **Boot installed Eagle OS** becomes the default entry
  and the menu is hidden, so a reboot with the ISO still attached starts
  the installed system automatically after a 2-second delay. Hold Esc
  during those 2 seconds to show the text menu; **Install Eagle OS**
  remains selectable for a reinstall.
- **Existing-install warning:** before the installer asks any question,
  it looks for the `eagle-root` root filesystem with the
  `/etc/eagle-os/installed` marker. If it finds one, it shows "Eagle OS
  is already installed" with the disk and boot-medium removal hint.
  **No** is the default; answering No (or pressing Esc) powers the
  machine off without changing anything. Only continue if you really
  want to overwrite the installation.

What to do:

1. If the installer shows "Eagle OS is already installed", choose **No**
   (or press Enter) and let the machine power off. Do not continue.
2. Detach the ISO from the VM's optical drive:
   - **VirtualBox:** Settings > Storage > select the optical drive >
     remove the ISO; or Devices > Optical Drives > Remove disk from
     virtual drive.
   - **VMware:** VM > Settings > CD/DVD > disconnect the drive and clear
     "Connect at power on".
   - **QEMU / virt-manager:** open the VM details, select the CD-ROM
     device, click Disconnect, or run
     `virsh domblklist <vm-name> --details`, then eject the CD-ROM with
     `virsh change-media <vm-name> <target> --eject`.
   - **Hyper-V:** Media > DVD Drive > Eject, or remove the DVD drive in
     VM settings.
3. If you leave the ISO attached, start the VM again and let the 2-second
   hidden delay pass, or hold Esc to show the GRUB menu and choose
   **Boot installed Eagle OS**.
4. If it still does not boot the installed system, move the virtual hard
   disk above the CD/DVD drive in the VM boot order, then start the VM
   again (or select the hard disk from the firmware boot menu).
5. If none of those boots the installed system, the installation did not
   finish cleanly. Boot the ISO again, check
   `/var/log/eagle-installer.log`, and reinstall after fixing the cause.

On a physical machine, remove the USB stick and start the machine again.
If the firmware still prefers the stick, move the hard disk above USB in
the firmware boot order or select **Boot installed Eagle OS** at the GRUB
menu.

The installer displays **Detected environment: Virtual machine (...)** or
**Detected environment: Physical machine** on its welcome, target-disk,
confirmation, and summary screens so you can tell which machine the
selected disk belongs to. A VM lists only disks attached to it; a
physical disk passed through to the VM appears as a normal disk and is
erased if selected. The host's disks do not appear unless they were
attached to the VM. The detection is a heuristic based on firmware and
CPU virtualization data.

## Booting the installed system into a rescue shell

The installed system boots automatically with a hidden 2-second text
menu, and GRUB recovery entries are disabled. When you show the menu, it
contains only Eagle OS (and its Advanced options) - there is no
UEFI/BIOS firmware-setup shortcut and no recovery entry. To get a rescue
shell:

1. Hold Esc (or Shift) during the first 2 seconds of boot to show the
   plain text GRUB menu.
2. Highlight the Eagle OS entry and press `e` to edit it.
3. Append `systemd.unit=rescue.target` (or `single`) to the `linux` line,
   then boot with Ctrl-X or F10.

You get a root maintenance shell for repairs; boot normally again once the
problem is fixed. The same hidden-menu trick exposes the plain text menu
when you need to pass other boot parameters, such as `nomodeset` for a
black screen. You can also boot any Linux rescue medium and chroot into
the installed system, as described in
[USAGE.md](USAGE.md#recovery-and-uninstalling).

## The installer cannot see the target disk

If the disk list does not contain the disk you want to install to:

- Open firmware setup and check the storage mode. Disks presented
  through RAID or Intel RST mode are not visible to the installer
  environment as plain block devices. Switch storage to AHCI/NVMe mode,
  save, and boot the USB stick again.
- Confirm what the boot medium can see with `lsblk`. If the disk is
  there but the installer is not offered it, make sure it is not the
  disk holding the running boot medium: the installer refuses that
  disk by design. Install to a different disk.
- A disk that is completely absent from `lsblk` is a firmware, cable,
  or hardware problem, not an installer setting.

## The installer fails part-way

The installer logs everything to `/var/log/eagle-installer.log` and shows
that log on failure. Read the last lines to find the failing step; it
saves the log to the target when the target is mounted, unmounts it,
removes any temporary chroot policy, and powers the machine off so it
cannot immediately boot the installer again. Fix the cause, then start
the machine again with the install medium and run the installer again.
The log is also copied to the installed system at
`/var/log/eagle-installer.log` when the installation finishes.

Common causes:

- **Mounted partitions.** A partition that is mounted cannot be
  formatted. Unmount it and start the installer again from the install
  medium.
- **Target is the boot medium.** Choose a different disk.
- **Disk too small.** The installed system needs roughly 16 GiB or more
  for the base desktop and expanded security toolkit, plus 512 MB for the
  EFI system partition in UEFI erase mode. Use a larger disk or partition;
  Manual mode refuses a root partition smaller than 16 GiB.
- **UEFI/BIOS mismatch.** Boot mode follows how the machine booted. If
  GRUB ends up installed for the wrong firmware mode, start the install
  medium again in the intended mode and reinstall.
- **Missing BIOS boot partition.** On a GPT disk, BIOS boot needs a 1 MB
  `ef02` partition. Erase mode creates one. In existing-partition mode
  on a GPT disk without one, add an `ef02` partition with `gdisk` first,
  or use erase mode.
- **Copy interrupted by low memory.** `rsync` copying the system from
  the boot medium can be slow under memory pressure on a 2 GB machine.
  Use a USB 3 stick and retry.

## Low memory (2 GB systems)

2 GB is the minimum supported amount of RAM; 4 GB is recommended. If the
installer is slow:

- Compressed swap and the OOM guard are active by default; on the
  installed system (or from a console, if one is available) check them
  with `zramctl`, `swapon --show`, and `systemctl status earlyoom`.
- Use a fast USB 3 stick; the installer environment runs from it.
- Remove `quiet` from the boot command line (edit the entry in the boot
  menu) to see where boot stalls.
- The installer copies the whole system to disk, so give it time on a
  2 GB machine instead of assuming it has hung.
- On the installed system, add a disk swap file if you need one; the
  installer does not create one, and zram remains the first swap device.

## Checksum mismatch after download

`sha256sum -c eagle-os-1.0-amd64.hybrid.iso.sha256` must print `OK`.
If it does not:

- Make sure the complete `iso` artifact was downloaded and extracted; a
  missing or partial file means a truncated ISO.
- Re-download the artifact from the same workflow run, then re-verify. Do
  not write a stick from an ISO whose checksum does not match.
- If the artifact itself is missing, trigger a new build or use the newest
  successful run on the Actions page. Artifacts are retained for 30 days.

## The installer does not start

The default **Install Eagle OS** entry adds `eagle.installer=1` to the kernel
command line. `eagle-installer.service` is a systemd oneshot unit that owns
tty1 and is ordered before LightDM; it is gated by
`ConditionPathExists=/run/live/medium`.

The boot medium has no login, so diagnose from the boot menu instead:

- Edit the GRUB entry (`e` at the boot menu) and remove `quiet` to see
  the kernel and systemd messages on the console.
- In a VM, read the serial console log: systemd reports a skipped unit, and
  the installer prints `EAGLE-INSTALLER-READY` when it starts.
- Verify the ISO checksum before writing the stick to rule out a corrupt
  image (there is no boot-menu integrity entry); see
  [USAGE.md](USAGE.md#verify-the-checksum).

LightDM is disabled on the boot medium by
`/etc/systemd/system/lightdm.service.d/50-eagle-live.conf`, so a greeter should
never appear there. Cancelling the installer or a failed installation powers
the machine off, because there is no live desktop to fall back to.

## Boot or shutdown is slow

- See which unit is holding the boot:
  `systemd-analyze blame` and `systemd-analyze critical-chain`.
- Check for failed or repeatedly restarting units: `systemctl --failed`.
- The image masks `systemd-oomd` and relies on `earlyoom` only; check
  `systemctl status earlyoom`. The tune is in `/etc/default/earlyoom`.
- **ClamAV signature downloads, ModemManager and the standalone
  wpa_supplicant service are disabled at boot. Start them on demand with
  `sudo systemctl start ModemManager` or
  `sudo systemctl start clamav-freshclam`.
- Optional security daemons from the expanded toolkit (for example
  `fail2ban`, `crowdsec`, `suricata`, `tor`, `privoxy`, `hostapd`,
  `dnsmasq`, `shorewall`, `firehol`) are installed but disabled at boot.
  Leave unused ones off; start only the one you need with
  `sudo systemctl start <unit>`. Do not enable alternative firewalls
  (`firewalld`, `shorewall`, `firehol`) alongside UFW without deciding
  which one should own the ruleset.
- CUPS is socket-activated; the daemon starts with the first print job.
- Shutdown is bounded by `/etc/systemd/system.conf.d/90-eagle-timeouts.conf`
  (`DefaultTimeoutStopSec=20s`). A service that still takes the full
  timeout is named in `journalctl -b -1` and should be reported.
- For a boot that appears stuck before the installer, remove `quiet`
  from the boot entry to see the last kernel and systemd message.

## No Plymouth splash before the installer

- Expected on the install-only medium: the live kernel command line sets
  `plymouth.enable=0`, so the text installer appears directly on the local
  console instead of a graphical splash that can leave a VM display black
  when the installer starts.
- On the installed system, Plymouth draws the branded boot splash. Check
  `/etc/default/grub` for `quiet splash`; removing `quiet` shows boot
  messages instead.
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

The installer asks for the keyboard layout, time zone, hostname and domain
(English is the only language). If you picked the wrong value, change it on
the installed system:

```bash
sudo dpkg-reconfigure tzdata
sudo dpkg-reconfigure keyboard-configuration
sudo update-locale LANG=en_US.UTF-8
```

Log out and back in (or reboot) for the changes to apply.

## How do I verify the ISO?

See [USAGE.md](USAGE.md#download-and-verify). In short: download the `iso`
artifact (it contains `eagle-os-1.0-amd64.hybrid.iso` and its `.sha256`),
then run `sha256sum -c eagle-os-1.0-amd64.hybrid.iso.sha256` on Linux/macOS
or `certutil -hashfile eagle-os-1.0-amd64.hybrid.iso SHA256` on Windows and
compare with the published hash. Only then write the USB stick.

## Where are the logs?

| Log | Location |
| --- | --- |
| Installer output and failures | `/var/log/eagle-installer.log` (also copied to the installed system) |
| Boot problems | Boot the USB stick with `quiet` removed and read the console, or read the serial log in a VM |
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
entry used (**Install Eagle OS** or **Boot installed Eagle OS**). For
build problems, include the CI run URL or the local command and its
output.
