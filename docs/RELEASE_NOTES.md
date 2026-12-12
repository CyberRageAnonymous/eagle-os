# Eagle OS 1.0 "Genesis" - release notes

Built to fly.

## Highlights

- **Eagle OS identity.** A single product, branded across `/etc/os-release`,
  `/etc/lsb-release`, motd/issue, hostname `eagle-os`, Plymouth and GRUB themes,
  wallpapers, the ASCII logo and the `eagle-info` summary tool. English is the
  default locale (`en_US.UTF-8`, UTC, US keyboard).
- **Custom kernel.** Linux 6.12.y LTS built from kernel.org sources with a
  Debian-derived configuration and `config/kernel/fragment.config`, carrying a
  `-eagle` localversion. The kernel image package is staged into the ISO; debug
  symbols and headers are not. The exact version and config origin are recorded
  in `out/kernel/kernel-build-info.txt`.
- **Desktop.** XFCE 4 with LightDM, Arc Dark / Papirus Dark, PipeWire, Firefox
  ESR, and a fail-safe boot entry for problematic graphics hardware. The panel
  layout, Whisker menu, Super shortcuts, terminal palette and JetBrains Mono
  font are preconfigured for new users.
- **Installer hardening.** The `whiptail` installer asks for multiple
  confirmations (including typing the exact device path), refuses to install on
  the disk holding the live medium, writes `/etc/fstab` by UUID, creates a
  password-based sudo user, locks the root password, removes live-only state
  (passwordless sudo, autologin, machine-id) and installs GRUB for BIOS or UEFI.
- **Low-RAM and laptop work.** Compressed zram swap (zstd, 50% of RAM),
  `earlyoom`, TLP battery profiles, `thermald`, `irqbalance`, a 32 MB volatile
  journal and trimmed background services keep the image usable on 2 GB. Broad
  Xorg drivers, Wi-Fi/GPU firmware, WWAN modem tools and extra filesystems widen
  laptop support. The image is smoke-tested in QEMU with 2 GB.
- **Security toolset.** A broad, Kali-style collection of more than 90
  packages: reconnaissance, web testing, sniffing/MITM, wireless, password
  attacks, forensics, reverse engineering, anonymity and hardware/RF tools,
  plus Metasploit Framework from a strictly pinned Kali source. See
  [SECURITY_TOOLS.md](SECURITY_TOOLS.md).
- **Build and verification.** Lint -> kernel -> ISO -> QEMU smoke test -> tagged
  release, with cached kernel packages and split release assets.

## Installation

1. Download `eagle-os-1.0-amd64.hybrid.iso` (or all `.part-*` files and join
   them first, in alphabetical order).
2. Verify: `sha256sum -c eagle-os-1.0-amd64.hybrid.iso.sha256`
3. Write to USB in DD mode: `sudo dd if=eagle-os-1.0-amd64.hybrid.iso of=/dev/sdX bs=4M status=progress oflag=sync`
4. Boot the USB device and choose **Eagle OS Live**. The live session logs in
   as `user` with password `live`.
5. Run **Install Eagle OS** from the desktop or execute
   `sudo eagle-installer`.

Full walkthrough: [USAGE.md](USAGE.md).

## Verification note

Each release carries a `.sha256` file for the assembled ISO; `sha256sum -c`
must print `OK` before you write the image. During the build,
`config/live-build/build.sh` also inspects the squashfs with `unsquashfs -cat`
to confirm the branded `/etc/os-release`, hostname `eagle-os`, Plymouth theme
and ASCII logo. The QEMU smoke test boots the image and requires the
`eagle-os login:` prompt without a kernel panic. These checks verify the image
that was built, not the bytes you downloaded - the release checksum covers
that.

## Known limitations

- The custom kernel is unsigned: Shim and signed GRUB are present, but firmware
  with Secure Boot enabled will reject the kernel. Disable Secure Boot.
- The installer is a destructive guided shell installer, not a graphical one;
  erase mode destroys every partition on the chosen disk.
- No persistence layer exists: live-session changes are lost on reboot.
- There is no automatic-update service; apt daily timers are disabled in the
  image and updates are manual.
- The security toolkit is a curated selection, not the complete Kali archive.
  Metasploit is the only Kali-packaged tool in the default image; other
  Kali-only tools can be installed explicitly from the pinned source.
- NVIDIA proprietary drivers are not bundled; the open `nouveau` driver and
  Mesa are included.
- Only amd64 is built, with BIOS and UEFI legacy boot. Signing the custom
  kernel is not implemented.

## Source and checksums

Kernel: https://kernel.org (version recorded in `kernel-build-info.txt`).
Build system: https://github.com/CyberRageAnonymous/eagle-os
Checksums: the `.sha256` file attached to this release.
