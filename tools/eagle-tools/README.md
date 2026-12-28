# eagle-tools

Rust implementations of four Eagle OS helper commands. The live image ships
these compiled binaries instead of the Bash/Python scripts of the same names;
the scripts under `config/includes.chroot/usr/local/bin/` stay in the tree as
readable fallbacks for source review and linting.

| binary | purpose |
| --- | --- |
| `eagle-info` | system summary (`info` alias, `--boot-greeting`) |
| `eagle-wallpaper-init` | seeds xfce4-desktop wallpaper keys once |
| `eagle-xfdesktop` | session wrapper: seed wallpaper, then exec xfdesktop |
| `eagle-trust-launchers` | marks live-session desktop launchers trusted via `gio` |

Properties:

- edition 2021, `rust-version = "1.75"` (Debian trixie ships rustc 1.85.1);
- zero external crates (std only, SHA-256 implemented in-crate);
- no `unsafe`;
- fully offline and locked (`--offline --locked`).

Build and test inside a Debian trixie container (matching the image glibc):

```sh
bash scripts/build-helpers.sh
```

This runs the unit and integration tests and installs the release binaries in
`out/helpers/`. `config/live-build/build.sh` stages those binaries over the
script fallbacks and gates the resulting squashfs for x86-64 ELF helpers.
`eagle-trust-launchers` shells out to `gio set`, so the image package list
includes `libglib2.0-bin`.

Behavioral notes:

- `eagle-wallpaper-init` accepts an `EAGLE_WALLPAPER` environment override
  (also supported by the Bash fallback) used by the regression test harness;
- `eagle-info` prints the identity line of the fallback logo from
  `/etc/os-release` (`PRETTY_NAME`, then `NAME VERSION_ID`, then `NAME`) instead
  of a hardcoded version;
- `eagle-trust-launchers` computes SHA-256 in-process and calls `gio set` once
  per launcher instead of importing `gi.repository.Gio` from Python.
