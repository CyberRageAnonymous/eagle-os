# 18 & 19 OS

**Two versions. One system.**

18 & 19 OS is a complete, installable Debian-based operating system built
entirely from source configuration: its own Linux kernel, a live ISO, an XFCE
desktop, and a consistent identity. Images are assembled with live-build inside
a Debian trixie container and produced by GitHub Actions.

- Base: Debian 13 (trixie)
- Kernel: custom Linux 6.12 LTS built from kernel.org sources
- Desktop: XFCE 4 with a dark amber/cyan identity
- Boot: hybrid ISO (BIOS via isolinux, UEFI via GRUB) in one image
- Installer: guided terminal installer, `18-19-installer`
- Language: English (system, code and documentation)

Dive deeper: [Architecture](docs/ARCHITECTURE.md), [Build guide](docs/BUILD.md),
[Usage](docs/USAGE.md), [Troubleshooting](docs/TROUBLESHOOTING.md).

## Highlights

| Area | What is included |
| --- | --- |
| Kernel | Linux 6.12.y with a Debian-derived config and a `-18-19` localversion |
| Userland | Debian trixie (main, contrib, non-free, non-free-firmware) |
| Desktop | XFCE 4, LightDM, Arc Dark, Papirus, PipeWire, Firefox ESR |
| Boot | One hybrid ISO: isolinux for BIOS, GRUB for UEFI, plymouth splash |
| Identity | Custom `/etc/os-release`, motd, GRUB theme, wallpapers, `18-19-info` |
| Installer | `whiptail` guided copy-to-disk with GRUB setup for BIOS or UEFI |
| Build | Fully automated lint -> kernel -> ISO -> QEMU smoke test -> release |

## Quick start

### 1. Get the image

Download `18-19-os-1.0-amd64.hybrid.iso` from the Releases page. Releases over
GitHub's 2 GB per-asset limit are attached as split parts; join them first:

```bash
cat 18-19-os-1.0-amd64.hybrid.iso.part-* > 18-19-os-1.0-amd64.hybrid.iso
sha256sum -c 18-19-os-1.0-amd64.hybrid.iso.sha256
```

### 2. Write it to a USB stick

```bash
sudo dd if=18-19-os-1.0-amd64.hybrid.iso of=/dev/sdX bs=4M \
    status=progress oflag=sync
```

Replace `/dev/sdX` with your USB device and double-check it with `lsblk`.
Any image writer works too (balenaEtcher, Rufus in DD mode, GNOME Disks).

### 3. Boot and try it

Choose **18 & 19 OS Live** in the boot menu. A fail-safe entry is also
available for problematic graphics hardware.

### 4. Install

Start **Install 18 & 19 OS** from the desktop, or run:

```bash
sudo 18-19-installer
```

The installer asks which disk to use, copies the live system, writes
`/etc/fstab` by UUID, installs GRUB for BIOS or UEFI, and creates your user.

## Live session credentials

| Item | Value |
| --- | --- |
| User | `user` |
| Password | `live` |
| sudo | The live user is granted `NOPASSWD: ALL` in `/etc/sudoers.d/18-19-live`, so no password is prompted (older docs mention `live` as the sudo password) |

Run `18-19-info` for a system summary with the 18 & 19 OS logo.

## What is inside

| Layer | Implementation |
| --- | --- |
| Kernel | Linux 6.12.y LTS, Debian-derived config plus `config/kernel/fragment.config`, `-18-19` localversion |
| Userland | Debian trixie, `minbase` variant, with free firmware and microcode packages |
| Desktop | XFCE 4, LightDM greeter, Arc Dark / Papirus Dark, PipeWire, Firefox ESR |
| Boot | Hybrid ISO, isolinux + GRUB, plymouth theme, custom GRUB theme and splash |
| Identity | `/etc/os-release`, issue, motd, hostname `18-19-os`, `18-19-info`, ASCII logo |

The exact package set lives in `config/live-build/packages.list.chroot`.

## Build from source

The heavy work runs in CI or in a local container; nothing is compiled on a
normal workstation. See [BUILD.md](docs/BUILD.md) for the full guide.

### CI (recommended)

```bash
gh workflow run build.yml -f target=all      # kernel + ISO
gh run watch                                # follow progress
gh run download <run-id> -n iso             # fetch the ISO artifact
```

Use `-f target=kernel` to rebuild only the kernel packages. A full build takes
roughly 60-120 minutes; the kernel result is cached between runs.

### Local container build

```bash
./scripts/build-kernel.sh      # build kernel debs (host build deps required)
./scripts/docker-build.sh      # assemble the ISO in debian:trixie
bash scripts/smoke-test.sh     # boot the ISO in QEMU
```

`make help` lists every target. `make lint` runs the fast, no-build checks.

## Repository layout

```
18-19-os/
|-- config/
|   |-- branding/                  identity, wallpaper, plymouth, GRUB, XFCE
|   |-- hooks/normal/              chroot hooks: 0100-branding, 0200-desktop,
|   |                              0300-installer
|   |-- includes.chroot/           files baked into the image (usr/local/bin)
|   |-- kernel/fragment.config     kernel configuration overrides
|   `-- live-build/                build.sh and packages.list.chroot
|-- scripts/
|   |-- build-kernel.sh            fetch, configure and build kernel debs
|   |-- docker-build.sh            containerized ISO build
|   |-- smoke-test.sh              headless QEMU boot verification
|   `-- lint.sh                    static checks (shell, XML, YAML, ASCII)
|-- .github/workflows/build.yml    lint -> kernel -> ISO -> smoke -> release
|-- docs/                          release notes and design guides
|-- Makefile                       local orchestration targets
`-- README.md                      this file
```

## Versioning and releases

Pushing a tag of the form `v1.0` triggers the workflow and publishes a GitHub
release with the ISO attached. Large images are split into `<2 GB` parts
(`*.part-01`, `*.part-02`, ...) plus a `.sha256` file. The kernel version and
config origin are recorded in `out/kernel/kernel-build-info.txt` and shipped in
the image.

## Known limitations

- The custom kernel is unsigned: disable Secure Boot to boot the image.
- The installer is a guided shell (`whiptail`) installer, not a graphical one.
- NVIDIA proprietary drivers are not preinstalled; install them from Debian's
  repositories after installation.

## License and credits

Project code is MIT licensed (see [LICENSE](LICENSE)). The Linux kernel is
GPL-2.0; Debian packages carry their own licenses, documented under
`/usr/share/doc/<package>/copyright`. Kernel sources come from kernel.org and
the userland from Debian. Full third-party notes are in
[LICENSE](LICENSE).
