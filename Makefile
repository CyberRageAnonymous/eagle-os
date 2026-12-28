# Eagle OS - development Makefile
#
# Heavy work (kernel, ISO) is designed to run in CI or containers.
# Local targets only orchestrate and validate.

SHELL := /bin/bash
PROJECT := Eagle OS
VERSION := 1.0.1

.PHONY: help lint helpers kernel iso docker-iso smoke clean distclean

help:
	@printf 'Eagle OS - available targets\n\n'
	@printf '  make lint        Validate shell, Rust, XML, YAML and branding (fast, no ISO)\n'
	@printf '  make helpers     Build the Rust helper binaries in a trixie container\n'
	@printf '  make kernel      Build the custom Linux kernel (host, needs build deps)\n'
	@printf '  make docker-iso  Build the ISO in a Debian trixie container (needs docker)\n'
	@printf '  make iso         Build the ISO directly (needs root, live-build and Rust)\n'
	@printf '  make smoke       Boot the built ISO in QEMU and wait for the installer\n'
	@printf '  make clean       Remove build artifacts\n\n'
	@printf 'CI: push to GitHub or run "gh workflow run build.yml"\n'

lint:
	bash scripts/lint.sh

helpers:
	bash scripts/build-helpers.sh

kernel:
	KERNEL_SERIES=$${KERNEL_SERIES:-6.12} ./scripts/build-kernel.sh

iso:
	@[ "$$(id -u)" = "0" ] || { echo "run as root, or use make docker-iso" >&2; exit 1; }
	bash scripts/build-helpers.sh --native
	bash config/live-build/build.sh

docker-iso:
	bash scripts/docker-build.sh

smoke:
	bash scripts/smoke-test.sh

clean:
	rm -rf out work work-kernel

distclean: clean
	git clean -xdf -e .env
