# 18 & 19 OS

**Two versions. One system.**

A complete, installable Debian-based operating system with its own Linux
kernel, identity and desktop, built entirely from source configuration.

- **Base:** Debian 13 (trixie)
- **Kernel:** custom Linux 6.12 LTS built from kernel.org sources
- **Desktop:** XFCE with a dark amber/cyan identity
- **Boot:** hybrid ISO - BIOS (isolinux) and UEFI (GRUB) in one image
- **Installer:** guided `18-19-installer` copies the live system to disk
- **Languages:** English (system, code and documentation)

---

## Quick start

### 1. Get the image

Download `18-19-os-1.0-amd64.hybrid.iso` from the Releases page.

Releases larger than GitHub's 2 GB per-asset limit are attached as split
parts. Join them first:

```bash
cat 18-19-os-1.0-amd64.hybrid.iso.part-* > 18-19-os-1.0-amd64.hybrid.iso
sha256sum -c 18-19-os-1.0-amd64.hybrid.iso.sha256
```

### 2. Write it to a USB stick

```bash
sudo dd if=18-19-os-1.0-amd64.hybrid.iso of=/dev/sdX bs=4M \
    status=progress oflag=sync
```

> Replace `/dev/sdX` with your USB device. Double-check it: `lsblk`.

Or use any image writer (balenaEtcher, Rufus in DD mode, GNOME Disks).

### 3. Boot and try it

Select **18 & 19 OS Live** in the boot menu. The live session logs in
automatically as `user`. The password for `live` and `sudo` is `live`.

### 4. Install

Start **Install 18 & 19 OS** from the desktop, or run:

```bash
sudo 18-19-installer
```

The installer erases the selected disk (after two confirmations), copies the
live system, installs GRUB for BIOS or UEFI, and creates your user account.

---

## What is inside

| Layer | Implementation |
| --- | --- |
| Kernel | Linux 6.12.y LTS, Debian-derived config, `-18-19` localversion |
| Init | systemd, live-boot, live-config |
| Userland | Debian trixie (main, contrib, non-free, non-free-firmware) |
| Desktop | XFCE 4, LightDM, Papirus/Arc Dark, PipeWire |
| Browser | Firefox ESR |
| Tools | GParted, GNOME Disks, Thunar, Mousepad, Ristretto, mpv, Evince |
| Boot art | Custom isolinux splash, plymouth theme, GRUB theme |
| Identity | `/etc/os-release`, issue, motd, `18-19-info`, ASCII logo |

Useful commands inside the system:

```bash
18-19-info            # system overview with the 18 & 19 OS logo
sudo 18-19-installer  # install to disk
```

---

## Build from source

All heavy lifting runs on GitHub Actions (or in a local container); nothing is
compiled on a normal workstation.

### CI (recommended)

```bash
gh workflow run build.yml          # build kernel + ISO
gh run watch                       # follow progress
gh run download <run-id> -n iso    # fetch the ISO artifact
```

A full build takes roughly 60-120 minutes: about 45-90 minutes for the kernel
(cached across runs) and 20-40 minutes for the ISO.

### Local container build

```bash
./scripts/build-kernel.sh          # needs build deps on the host
./scripts/docker-build.sh          # builds the ISO in debian:trixie
bash scripts/smoke-test.sh         # boots the ISO in QEMU
```

`make help` lists every target.

### Requirements

- Kernel build: `build-essential bc bison flex libelf-dev libssl-dev
  dpkg-dev fakeroot rsync kmod cpio zstd xz-utils`
- ISO build: Docker (the script uses a `debian:trixie` container)
- Smoke test: `qemu-system-x86`

---

## Repository layout

```
config/
  kernel/fragment.config     kernel configuration overrides
  branding/                  identity, wallpapers, plymouth, GRUB, XFCE
  live-build/                package list and ISO assembly script
  hooks/normal/              chroot hooks (branding, desktop, installer)
  includes.chroot/           files baked into the image
scripts/
  build-kernel.sh            fetch + configure + build the kernel debs
  docker-build.sh            containerized ISO build
  smoke-test.sh              headless QEMU boot verification
  lint.sh                    static checks (shell, XML, YAML, ASCII)
.github/workflows/build.yml  lint -> kernel -> ISO -> smoke -> release
docs/                        release notes and design notes
```

---

## Versioning and releases

Tags of the form `v1.0` trigger a GitHub release with the ISO attached
(split into <2 GB parts). The kernel version and config are recorded in
`out/kernel/kernel-build-info.txt` and shipped with the image.

## License

Project code: MIT (see `LICENSE`).
Kernel: GPL-2.0. Debian packages: their respective licenses.

---

**18 & 19 OS** - Two versions. One system.
