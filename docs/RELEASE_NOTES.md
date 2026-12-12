# 18 & 19 OS 1.0 "Genesis" - release notes

Two versions. One system.

## Highlights

- Debian 13 (trixie) base with a custom Linux 6.12 LTS kernel built from
  kernel.org sources.
- Hybrid boot image: BIOS (isolinux) and UEFI (GRUB) in a single ISO.
- XFCE desktop with a dark amber/cyan identity, custom plymouth boot splash,
  GRUB theme, LightDM greeter and wallpapers.
- Live session with `user` / `live`, plus a guided installer that copies the
  live system to disk with GRUB (BIOS or UEFI).
- Firmware packages for common Wi-Fi, GPU and Bluetooth hardware.

## Installation

1. Download the ISO (or all `.part-*` files and join them first).
2. Verify: `sha256sum -c 18-19-os-1.0-amd64.hybrid.iso.sha256`
3. Write to USB: `sudo dd if=18-19-os-1.0-amd64.hybrid.iso of=/dev/sdX bs=4M status=progress oflag=sync`
4. Boot the USB device and choose "18 & 19 OS Live".
5. Run "Install 18 & 19 OS" from the desktop or execute `sudo 18-19-installer`.

## Known limitations

- Secure Boot support depends on the shim/signed GRUB packages available at
  build time; if the image was built without them, disable Secure Boot.
- The installer is a guided shell installer, not a graphical installer.
- NVIDIA proprietary drivers are not preinstalled; use Debian's repositories.

## Checksums

See the `.sha256` file attached to this release.

## Source

Kernel: https://kernel.org (version recorded in `kernel-build-info.txt`).
Build system: https://github.com/CyberRageAnonymous/18-19-os
