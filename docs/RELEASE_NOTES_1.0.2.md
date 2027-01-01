# Eagle OS 1.0.2 "Genesis" - release notes

Built to fly.

Eagle OS 1.0.2 "Genesis" is an install-only, English-language XFCE system
based on Debian 13 (trixie), with a guided terminal installer and the custom
`6.12.121-eagle` kernel (Debian-derived config plus
`config/kernel/fragment.config`). This release keeps the 1.0.1 feature set
and focuses on boot speed, installer speed, lower CPU/RAM use and more helper
logic in Rust. For historical notes, see
[RELEASE_NOTES_1.0.1.md](RELEASE_NOTES_1.0.1.md) and
[RELEASE_NOTES.md](RELEASE_NOTES.md).

These notes describe Eagle OS 1.0.2. The 1.0.2 ISO has been built and
smoke-tested in CI; see **Verification status** below.

## Version and branding

- Branding, `/etc/os-release` (`VERSION_ID="1.0.2"`, `VERSION="1.0.2
  (Genesis)"`, `VERSION_CODENAME=genesis`), `/etc/lsb-release`, the Makefile,
  the kernel package (`PKGVER` defaults to `1.0.2-1`) and the Rust crate
  (`1.0.2`) agree on 1.0.2. The active documentation and installer prompts
  were updated as well; historical 1.0/1.0.1 references remain in their
  release notes and package-list comments.

## Faster, leaner kernel

`config/kernel/fragment.config` now tunes the kernel for a 2 GB desktop, and
`scripts/build-kernel.sh` verifies every symbol after `olddefconfig`:

- **Full preemption by default, dynamically switchable**: `CONFIG_PREEMPT=y`
  with `CONFIG_PREEMPT_DYNAMIC=y` (and `PREEMPT_VOLUNTARY`/`PREEMPT_NONE`
  off), improving desktop responsiveness under load.
- **Transparent huge pages in `madvise` mode**: `TRANSPARENT_HUGEPAGE=y`,
  `TRANSPARENT_HUGEPAGE_MADVISE=y` and `TRANSPARENT_HUGEPAGE_ALWAYS=n`, so
  `khugepaged` does not spend CPU or waste memory on 2 GB machines unless a
  program asks for huge pages.
- **Smaller, faster modules**: zstd module compression
  (`MODULE_COMPRESS_ZSTD=y`, XZ and GZIP off) replaces xz-compressed modules.
- **Debug and large-server overhead trimmed**: `KALLSYMS_ALL=n`,
  `SLUB_DEBUG=n`, `MAXSMP=n` with `NR_CPUS=64`, and
  `INIT_ON_ALLOC_DEFAULT_ON=n`.
- **Common storage built in**: `ATA_PIIX`, `ATA_GENERIC`, `BLK_DEV_SD`,
  `BLK_DEV_SR` and `CDROM` are built-in alongside the existing SATA AHCIs,
  NVMe, USB storage and live-image filesystems. The live initramfs no longer
  needs to carry storage modules for normal SATA/PATA/CD-ROM PCs.
- All existing build gates remain: x86-64 baseline ISA for kernel,
  decompressor and EFI stub; built-in USB/HID/PS/2/I2C input; EFI/framebuffer
  handoff; squashfs/overlay/loop/ISO9660; and the `Provides:
  wireguard-modules` package declaration.

## Smaller, faster live initramfs

The 1.0.1 initrd was 132,045,850 bytes (about 126 MiB) because it bundled the
full DRM/GPU module set (32 modules) plus 198 MiB (208 MB) of uncompressed GPU
and network firmware across 1,040 files. The live image now builds a minimal
initramfs:

- `config/includes.chroot/etc/initramfs-tools/conf.d/99-eagle.conf` sets
  `MODULES=list` and `COMPRESS=zstd`.
- `config/includes.chroot/etc/initramfs-tools/modules` lists the additional
  storage modules needed beyond the built-ins: `vmd`, `mmc_block`,
  `sdhci_pci`, `sdhci_acpi`, `rtsx_pci` and `rtsx_pci_sdmmc`.
- `0050-initramfs-config.hook.chroot` verifies that configuration, disables
  `auto_add_modules net` in live-boot's initramfs hook (the installer needs
  no network drivers in the initrd), and makes the initramfs-tools kms hook
  skip its DRM module bundle in list mode.
- `0150-initramfs.hook.chroot` still creates every missing initrd, and now
  also fails the build if an initrd exceeds 64 MB or if `lsinitramfs` finds
  any `/usr/lib/firmware/` entry or DRM kernel module inside it.
- The installer does not ship the live initrd. Before
  `update-initramfs -c -k all` it removes the target's `99-eagle.conf` and
  restores `/etc/initramfs-tools/modules` to the default template, so the
  installed system regenerates in full `MODULES=most` mode with complete
  hardware, GPU and Plymouth coverage.

## Squashfs defaults to zstd level 19

`config/live-build/build.sh` now defaults to `COMPRESSION=zstd` with
`SQUASHFS_LEVEL=19`. zstd decompresses much faster than xz during live boot,
installer copy and first boot, while level 19 keeps the ISO compact for weak
connections. `COMPRESSION=xz` and an explicit `SQUASHFS_LEVEL` remain
available for manual builds, and `scripts/lint.sh` and the ISO gates enforce
the new default.

## Hardening without the performance penalty

`hardening-runtime` stays installed, but its most damaging defaults are
neutralised:

- The package's `/etc/default/grub.d/01_hardening.cfg` drop-in, which
  appended `kaslr pti=on slab_nomerge page_poison=1 slub_debug=FPZ nosmt`
  after Eagle OS's GRUB defaults, is deleted by
  `0100-branding.hook.chroot` in the live image and by the installer in the
  target.
- The new `/etc/sysctl.d/99-eagle-performance.conf` sorts after
  `/usr/lib/sysctl.d/10-hardening.conf` and overrides three values that hurt
  usability or performance: `user.max_user_namespaces=15000` (instead of
  `0`, keeping browser/`bwrap` sandboxes working while still bounding
  namespace creation), `kernel.perf_event_paranoid=2` (instead of `3`) and
  `net.core.bpf_jit_harden=0` (instead of `2`).
- `99-eagle-hardening.conf` keeps the conservative settings:
  `kernel.kptr_restrict=1`, `kernel.dmesg_restrict=1`,
  `kernel.kexec_load_disabled=1`, `kernel.yama.ptrace_scope=1`,
  `kernel.randomize_va_space=2`, `kernel.unprivileged_bpf_disabled=1`,
  protected hardlinks/symlinks, `fs.suid_dumpable=0` and the IPv4/IPv6
  network hardening rules. The 0500 and 0600 hooks ship matching fallbacks.
- The ISO build gates the absence of the hardening GRUB drop-in, the
  presence of `MODULES=list` and the presence of the performance sysctl
  overrides in the finished squashfs.

## Desktop responsiveness and startup

- Firefox ESR (`/etc/firefox-esr/eagle.js`) uses 2 content processes, a
  64 MiB disk cache with smart sizing off, a 32 MiB memory cache, six URL
  bar results, and disables network prefetch, predictor and speculative
  connection preconnect. Fission, sandboxing and security preferences are
  unchanged.
- GTK3 and GTK4 settings disable animations (`gtk-enable-animations=0`), and
  `xfwm4.xml` disables desktop zoom; the 0200 and 0700 hooks also seed
  `EnableAnimations=false` and the GTK skeleton settings.
- The duplicate `/etc/xdg/autostart/eagle-wallpaper.desktop` entry is removed.
  The wallpaper seeder already runs before `xfdesktop` through
  `eagle-xfdesktop`, so the autostart entry only duplicated work. The 0500
  hook and ISO build gate the removal.

## Rust helper binaries

- A shared `eagle_tools::seeder` module now holds the wallpaper seeding logic.
  `eagle-xfdesktop` calls it in-process instead of forking and executing
  `/usr/local/bin/eagle-wallpaper-init`; the standalone CLI keeps its
  interface and tests for compatibility. Every failure path still exits
  silently/zero as before.
- The seeder reuses the successful `xfconf-query -l` probe as its property
  listing instead of querying it a second time, and `cmd::is_executable`
  caches the process's effective UID/GID/groups from `/proc/self/status`.
- The release profile uses `lto = "fat"`, `codegen-units = 1`, `strip = true`,
  `debug = false` and `panic = "abort"`.
- Test coverage remains 32 unit tests, 10 CLI integration tests and the
  shared `scripts/test-wallpaper-init.sh` harness run against both the Bash
  fallback and the Rust binary.

## Website and publication status

The website remains on the previously tested 1.0 (Genesis) build until
publishing 1.0.2 is explicitly approved via the **Publish approved build**
workflow (protected `release` environment). The ISO is distributed as a
GitHub Actions `iso` artifact, not a GitHub Release; there is no release
signing in 1.0.2, so verification is by SHA-256 checksum only.

## Verification status

Eagle OS 1.0.2 was built and tested by the `Build Eagle OS` workflow in run
`52641173674` on commit `69cc773682a0811575d908ea31256d6badaa4cb3`:

- `Lint`, the pinned `6.12.121-eagle` kernel build with its baseline-CPU QEMU
  boot test, the ISO build, the QEMU BIOS smoke test and the QEMU UEFI (OVMF)
  smoke test all passed.
- ISO artifact `18202791256` (`iso.zip`) has size 3517983162 bytes; its
  `eagle-os-1.0.2-amd64.hybrid.iso` is 3517982720 bytes with SHA-256
  `72f091e92f18a1ba7d69fbd9f310329a9f54ec1595e0f0150640f066dcc58df6`.

Publication of 1.0.2 and the website update still require explicit approval;
until then the public website remains on the tested 1.0 build.

Source: https://github.com/CyberRageAnonymous/eagle-os - see [BUILD.md](BUILD.md)
and [ARCHITECTURE.md](ARCHITECTURE.md).
