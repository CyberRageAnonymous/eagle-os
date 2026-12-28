//! eagle-trust-launchers - mark the live desktop launchers as trusted.
//!
//! Thunar refuses to run a .desktop file from a user-writable folder
//! unless it carries Xfce's trust flag (`metadata::xfce-exe-checksum`,
//! a SHA-256 of the file kept in the gvfs metadata store).  The live
//! home is created from /etc/skel at boot, so the flag cannot be shipped
//! in the image; set it once per live session, before the user can click
//! the icons.  The original used Python + Gio; this version shells out
//! to `gio set` with a pure-Rust SHA-256.

use std::env;
use std::fs;
use std::path::{Path, PathBuf};
use std::process::{self, Command};
use std::thread;
use std::time::Duration;

use eagle_tools::cmd;
use eagle_tools::sha256;

const LIVE_MEDIUM: &str = "/run/live/medium";
const CHECKSUM_ATTRIBUTE: &str = "metadata::xfce-exe-checksum";
const GIO: &str = "/usr/bin/gio";

/// Collect `$HOME/Desktop/*.desktop` (hidden files skipped, like glob),
/// sorted the way Python's `sorted(glob.glob(...))` ordered them.
fn launcher_paths(desktop: &Path) -> Vec<PathBuf> {
    let mut paths: Vec<PathBuf> = Vec::new();
    if let Ok(entries) = fs::read_dir(desktop) {
        for entry in entries.flatten() {
            let name = entry.file_name();
            let name = name.to_string_lossy();
            if name.starts_with('.') || !name.ends_with(".desktop") {
                continue;
            }
            paths.push(entry.path());
        }
    }
    paths.sort();
    paths
}

fn main() {
    if !Path::new(LIVE_MEDIUM).is_dir() {
        process::exit(0);
    }
    let home = match env::var_os("HOME") {
        Some(home) if !home.is_empty() => home,
        _ => process::exit(0),
    };
    let desktop = Path::new(&home).join("Desktop");
    if !desktop.is_dir() {
        process::exit(0);
    }
    if !cmd::have_cmd(GIO) {
        process::exit(0);
    }

    // Let the session bus and gvfsd-metadata come up first.  Only reached
    // when all live conditions hold, like the bash script.
    thread::sleep(Duration::from_secs(2));

    for path in launcher_paths(&desktop) {
        // A missing file or an unavailable metadata service must never
        // break the session; the only consequence is the usual trust
        // prompt.  Every error is ignored, as in the Python original.
        let Ok(bytes) = fs::read(&path) else {
            continue;
        };
        let digest = sha256::sha256_hex(&bytes);
        let _ = Command::new(GIO)
            .arg("set")
            .arg("-t")
            .arg("string")
            .arg(&path)
            .arg(CHECKSUM_ATTRIBUTE)
            .arg(&digest)
            .output();
    }

    process::exit(0);
}
