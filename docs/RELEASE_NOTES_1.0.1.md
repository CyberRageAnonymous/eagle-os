# Eagle OS 1.0.1 "Genesis" - release notes

Built to fly.

Eagle OS 1.0.1 "Genesis" is an install-only, English-language XFCE system
based on Debian 13 (trixie), with a guided terminal installer and a custom
Linux kernel from the 6.12.y series (`6.12.121-eagle` when the CI-pinned
version is used): Debian-derived config plus `config/kernel/fragment.config`,
x86-64 baseline ISA for the kernel, decompressor and UEFI EFI stub, and
built-in USB/HID/PS/2/I2C input enforced at build time. For historical 1.0
release notes, see [RELEASE_NOTES.md](RELEASE_NOTES.md).

These notes describe Eagle OS 1.0.1. The 1.0.1 ISO has been built and
smoke-tested in CI; see **Verification status** below.

## Version and branding

- Branding, `/etc/os-release` (`VERSION_ID="1.0.1"`, `VERSION="1.0.1
  (Genesis)"`, `VERSION_CODENAME=genesis`), `/etc/lsb-release`, the Makefile,
  the kernel package (`PKGVER` defaults to `1.0.1-1`) and the Rust crate
  (`1.0.1`) agree on 1.0.1; kernel and ISO builds derive their version from
  branding, and `scripts/lint.sh` checks for version drift and stale strings.

## Kernel packaging fix

- `scripts/build-kernel.sh` patches `scripts/package/mkdebian` so the custom
  `linux-image-<version>-eagle` package declares `Provides: wireguard-modules`
  plus `Depends: kmod, initramfs-tools ...`. Without this, apt satisfied the
  WireGuard virtual dependency with Debian's stock kernel and pulled an
  unintended Debian RT kernel into the image alongside the Eagle kernel.
  Post-build `dpkg-deb -f` assertions fail if either field is missing.

## ISO build gates and compression

`config/live-build/build.sh` verifies the finished squashfs and fails the
build on regressions:

- Only the Eagle kernel package is installed; it declares
  `Provides: wireguard-modules`, and its package version matches the image
  version (guards against stale kernel `.deb` files).
- `/boot` holds only the matching `vmlinuz`, `initrd.img`, `config` and
  `System.map` files; `/usr/lib/modules` holds only the matching module tree.
- Unintended enabled units, stale masked-unit/syslog aliases and pruned
  autostart entries are absent; required enablement links (NetworkManager,
  Bluetooth, CUPS socket, UFW, auditd, AppArmor) and Xfce/Eagle autostart
  entries remain.
- The four helpers are the exact staged x86-64 ELF binaries, and
  `/usr/bin/gio` (from `libglib2.0-bin`) is present for
  `eagle-trust-launchers`.
- Squashfs compression remains `xz` by default; optional `COMPRESSION=zstd`
  and `SQUASHFS_LEVEL` knobs allow faster compression when desired.

## Rust helper binaries

- Four helpers now have zero-dependency, std-only Rust implementations in
  `tools/eagle-tools/` (edition 2021, no `unsafe`): `eagle-info`,
  `eagle-wallpaper-init`, `eagle-xfdesktop` and `eagle-trust-launchers`.
- `scripts/build-helpers.sh` builds and tests them in a `debian:trixie`
  container (or natively with `--native`) and writes stripped release binaries
  to `out/helpers/`. `scripts/docker-build.sh` runs it before the ISO build,
  and `build.sh` stages the binaries over the readable script fallbacks.
- Bash/Python fallback scripts remain in `config/includes.chroot/usr/local/bin/`
  as readable references; compiled binaries are not committed. `scripts/lint.sh`
  runs the Rust unit/CLI tests and the shared wallpaper-init regression suite
  when `cargo` is available; CI installs the Rust toolchain for the lint job.

## Service and autostart pruning

- The `0500-performance` hook also disables `usbguard.service` and
  `usbguard-dbus.service` at boot and clears package-shipped enablement links,
  stale aliases and system-wide XDG autostart entries for optional tray applets;
  masked units are re-masked after cleanup. Optional daemons stay installed but
  disabled so they do not open ports, run scanners or consume RAM, while
  NetworkManager, Bluetooth, the CUPS socket, UFW, auditd and AppArmor stay on.

## Expanded security toolkit

- `config/live-build/packages-security.list.chroot` grows from 529 entries
  (144 core + 385 extended) to 594 entries (144 core + 450 extended): 65 new
  Debian trixie packages in recon/DNS/IPv6 (9), web/HTTP2/VoIP (5), password
  attacks (2), reverse engineering and binary analysis (11), forensics and
  file analysis (10), hardware/embedded/NFC/mobile/SDR (17), and
  hardening/auditing/anonymity (11).
- The 65 direct additions select about 171 packages including transitive
  dependencies, roughly +193 MB installed and +47 MB download in an apt
  dry-run. All additions come from Debian trixie; no new Kali packages were
  added and the existing pinned Kali-sourced entries are unchanged.
- **Applications > Eagle Security** grows from 99 to 149 curated launchers,
  including a new **Hardware and Embedded** submenu with 13 launchers.
- The OpenSCAP launcher example now points to
  `/usr/share/xml/scap/ssg/content/ssg-debian12-ds.xml`, supplied by
  `ssg-debian` (Debian 11/12 SCAP content; the trixie package does not provide
  a Debian 13 datastream).

## Website and publication status

The website remains on the previously tested 1.0 (Genesis) build until the
1.0.1 ISO completes build and smoke tests and is explicitly approved via the
**Publish approved build** workflow (protected `release` environment). The ISO
is distributed as a GitHub Actions `iso` artifact, not a GitHub Release; there
is no release signing in 1.0.1, so verification is by SHA-256 checksum only.

## Verification status

Eagle OS 1.0.1 was built and tested by the `Build Eagle OS` workflow in run
`52217912657` on commit `a20e3571087004ac9b7bfebce1928d59f7addbba`:

- `Lint`, the pinned `6.12.121-eagle` kernel build with its baseline-CPU QEMU
  boot test, the ISO build, the QEMU BIOS smoke test and the QEMU UEFI (OVMF)
  smoke test all passed.
- ISO artifact `18023617354` (`iso.zip`) has size 3515808186 bytes; its
  `eagle-os-1.0.1-amd64.hybrid.iso` is 3515807744 bytes with SHA-256
  `3677375685837c41c27fa7617d77520a38e1795171a33ce60c94e721a76ad7f1`.

Publication of 1.0.1 and the website update still require explicit approval;
until then the public website remains on the tested 1.0 build.

Source: https://github.com/CyberRageAnonymous/eagle-os - see [BUILD.md](BUILD.md)
and [ARCHITECTURE.md](ARCHITECTURE.md).
