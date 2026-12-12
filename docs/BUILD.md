# Build guide

This guide covers local builds and CI. An overview of the pipeline is in
[ARCHITECTURE.md](ARCHITECTURE.md).

## Prerequisites

| Requirement | Needed for | Notes |
| --- | --- | --- |
| Debian trixie host or container | everything | CI uses `ubuntu-latest` for the kernel and `debian:trixie` for the ISO |
| Docker | ISO | Host user must be in the `docker` group; the container runs with `--privileged` |
| Kernel build deps | kernel | `build-essential bc bison flex libelf-dev libssl-dev dpkg-dev fakeroot rsync kmod cpio zstd xz-utils python3 debhelper` |
| QEMU | smoke test | package `qemu-system-x86` |
| GitHub CLI (`gh`) | CI | authenticated with `gh auth login` |

Install the kernel dependencies on a Debian/Ubuntu host with:

```bash
sudo apt-get update
sudo apt-get install -y --no-install-recommends \
    build-essential bc bison flex libelf-dev libssl-dev dpkg-dev \
    fakeroot rsync kmod cpio zstd xz-utils python3 debhelper
```

No build step requires root on the host: the kernel script builds as a normal
user, and the ISO script isolates root work inside the container.

## Build the kernel locally

```bash
./scripts/build-kernel.sh
```

The script writes Debian packages to `out/kernel/` and a manifest to
`out/kernel/kernel-build-info.txt`. It resolves the latest release of the
configured series from kernel.org, bases the config on Debian's
`linux-config-6.12` package, applies `config/kernel/fragment.config`, and builds
with `make bindeb-pkg`.

Environment variables:

| Variable | Default | Meaning |
| --- | --- | --- |
| `KERNEL_SERIES` | `6.12` | Upstream series to track |
| `KERNEL_VERSION` | empty | Exact version such as `6.12.48`; empty means latest of the series |
| `JOBS` | `nproc` | Parallel `make` jobs |
| `OUT` | `<repo>/out/kernel` | Directory for `.deb` packages, config and manifest |
| `WORK` | `<repo>/work-kernel` | Scratch directory for the tarball and source tree |
| `KDEB_PKGVERSION` | `1.0-1` | Debian package version passed to `bindeb-pkg` |

Pin a version and control parallelism like this:

```bash
KERNEL_VERSION=6.12.48 JOBS=8 ./scripts/build-kernel.sh
```

The `Makefile` wrapper sets the series for you:

```bash
make kernel
```

## Build the ISO locally

With kernel packages in `out/kernel/`:

```bash
./scripts/docker-build.sh
```

The script checks for `out/kernel/linux-image-*.deb`, starts a privileged
`debian:trixie` container with the repository mounted at `/build`, installs the
live-build toolchain, runs `config/live-build/build.sh`, and fixes file
ownership back on the host. The result is:

```
out/18-19-os-1.0-amd64.hybrid.iso
out/18-19-os-1.0-amd64.hybrid.iso.sha256
```

The version string comes from `VERSION_ID` in `config/branding/os-release`
(falling back to `1.0`). To build directly on a Debian trixie host instead of
using Docker, run `sudo make iso` (root is required by `debootstrap`).

## Full local sequence

```bash
git clone https://github.com/CyberRageAnonymous/18-19-os.git
cd 18-19-os

bash scripts/lint.sh             # fast, no-build checks
./scripts/build-kernel.sh        # kernel debs in out/kernel/
./scripts/docker-build.sh        # ISO in out/
bash scripts/smoke-test.sh       # boots the ISO in QEMU
```

`make help` prints all available targets: `lint`, `kernel`, `docker-iso`,
`iso`, `smoke`, `clean`. `make clean` removes `out`, `work` and `work-kernel`.

The smoke test boots the ISO with `qemu-system-x86_64 -m 2048 -smp 2 -nographic`
and waits up to `BOOT_TIMEOUT` seconds (default 420) for the `18-19-os login:`
prompt. A kernel panic fails immediately; a timeout on success is expected
because QEMU is left running. Logs go to `out/smoke-test.log`.

## CI usage

Trigger a build from a checkout of the repository:

```bash
gh workflow run build.yml -f target=all
gh workflow run build.yml -f target=kernel
gh workflow run build.yml -f target=all -f kernel_version=6.12.48
```

`target=all` (the default) builds the kernel and then the ISO;
`target=kernel` builds and uploads only the kernel packages. Leaving
`kernel_version` blank resolves the latest release of the 6.12 series.

Watch and download:

```bash
gh run watch                       # follow the most recent run
gh run list --workflow build.yml   # find a run id
gh run download <run-id> -n iso    # ISO and .sha256
gh run download <run-id> -n kernel-debs
```

Artifacts are retained for 30 days. The ISO artifact is uploaded even when
the smoke test fails.

Cache behavior: the `kernel` job restores `out/kernel` from `actions/cache@v4`.
The key is `kernel-6.12-<version>-<hash of fragment.config and build-kernel.sh>`.
An exact hit skips the kernel compile; changing the fragment, the build script,
the series or the pinned version produces a fresh build. Cache entries are
shared across runs of the branch.

## How to bump the kernel series

1. Change `KERNEL_SERIES` in `.github/workflows/build.yml` (and the `kernel`
   target in `Makefile` if you want local parity).
2. Check that `config/kernel/fragment.config` still uses valid symbols for the
   new series; `olddefconfig` drops unknown ones automatically.
3. Optionally pin `KERNEL_VERSION` when dispatching the workflow to test a
   single release first.
4. Run `bash scripts/lint.sh` and a `target=kernel` build, then a full build.

To bump only the point release within 6.12, pin `KERNEL_VERSION`; the cache key
will change and a new kernel will be built.

## How to add packages

Edit `config/live-build/packages.list.chroot`: one exact lowercase package name
per line, no versions, comments start with `#`. The lint script rejects spaces
and uppercase letters on non-comment lines. Packages from `non-free` and
`non-free-firmware` are allowed by the `lb config` archive areas. Rebuild the
ISO afterwards; the kernel does not need to be rebuilt.

Installer dependencies (`whiptail`, `sgdisk` via `gdisk`, `rsync`, `grub*`,
`parted`, `dosfstools`, `e2fsprogs`) are already present and should be kept.

## How to change branding

Edit files under `config/branding/`:

- Identity: `os-release`, `lsb-release`, `issue`, `issue.net`, `motd`.
  Keep `NAME="18 & 19 OS"` and `ID=eighteennineteen` because the lint and
  squashfs verification steps check them.
- Artwork: `wallpapers/18-19-wallpaper.svg` is rendered to several PNG sizes,
  the GRUB background and the bootloader splash (`syslinux/splash.svg`).
- Boot themes: `plymouth/18-19/` and `grub/theme.txt`.
- Desktop: `xfce4/xfce4-desktop.xml`; greeter and XFCE settings are applied by
  `config/hooks/normal/0200-desktop.hook.chroot`.
- Text: `ascii-logo.txt`, shown by `18-19-info`.

Then rebuild the ISO. The hooks treat every source as optional, so a missing
file degrades gracefully instead of failing the build.

## Troubleshooting build failures

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `debhelper` or `dpkg-deb` errors during `bindeb-pkg` | Missing kernel build dependencies | Install the full dependency list above, especially `debhelper`, `dpkg-dev` and `fakeroot` |
| Kernel config mismatch, many new/unset options after `olddefconfig` | Fragment symbol removed or renamed upstream | Check `scripts/config` warnings, update `config/kernel/fragment.config`, delete `$WORK/config-base` to re-extract the Debian config |
| ISO build fails with permission or mount errors | Docker not privileged or user not in `docker` group | Use the provided `scripts/docker-build.sh` (it passes `--privileged`) and add your user to the `docker` group |
| `No kernel packages found` from the ISO script | Kernel built to a custom `OUT`, or not built at all | Run `./scripts/build-kernel.sh` first, or pass `KERNEL_DEBS` pointing at the directory with `linux-image-*.deb` |
| `no SVG renderer` | Neither `rsvg-convert` nor `convert` is installed | Install `librsvg2-bin` or `imagemagick` inside the container image |
| Build stops with "No space left on device" | Kernel source, chroot and squashfs need several GB | Run `make clean`, free space (CI removes large preinstalled toolchains), and set `WORK`/`OUT` to a larger disk |
| Lint reports non-ASCII bytes | A non-English or smart-quote character slipped into a source file | Replace it with plain ASCII; documentation must be English and ASCII only |
| Smoke test fails with a kernel panic | Broken kernel/config | Inspect `out/smoke-test.log`, fix the fragment and rebuild the kernel |

## Reproduce a release

Release builds are triggered by tags:

```bash
git tag v1.0
git push origin v1.0
```

The workflow then publishes a release named `18 & 19 OS 1.0`, splitting the ISO
into 1900 MB numbered parts and adding a `.sha256` file. The release notes come
from `docs/RELEASE_NOTES.md`. Update that file and the version fields in
`config/branding/os-release` before tagging so the image identity and the
release match.
