//! Look up executables on `PATH` and run external commands without a shell.

use std::env;
use std::fs;
use std::io;
use std::os::unix::fs::MetadataExt;
use std::path::Path;
use std::process::{Command, Output};
use std::sync::OnceLock;

/// The Rust equivalent of bash `command -v`: is `name` an executable file
/// reachable through `PATH`?  Absolute/relative paths containing `/` are
/// checked directly.
pub fn have_cmd(name: &str) -> bool {
    if name.contains('/') {
        return is_executable(Path::new(name));
    }
    match env::var_os("PATH") {
        None => false,
        Some(paths) => env::split_paths(&paths).any(|dir| is_executable(&dir.join(name))),
    }
}

/// Effective uid, effective gid and supplementary groups of this process,
/// read once from `/proc/self/status` (Linux-only, like the target OS).
fn effective_ids() -> &'static Option<(u32, u32, Vec<u32>)> {
    static CACHE: OnceLock<Option<(u32, u32, Vec<u32>)>> = OnceLock::new();
    CACHE.get_or_init(read_effective_ids)
}

fn read_effective_ids() -> Option<(u32, u32, Vec<u32>)> {
    let status = fs::read_to_string("/proc/self/status").ok()?;
    let mut uid = None;
    let mut gid = None;
    let mut groups = Vec::new();
    for line in status.lines() {
        if let Some(rest) = line.strip_prefix("Uid:") {
            uid = rest
                .split_whitespace()
                .nth(1)
                .and_then(|value| value.parse::<u32>().ok());
        } else if let Some(rest) = line.strip_prefix("Gid:") {
            gid = rest
                .split_whitespace()
                .nth(1)
                .and_then(|value| value.parse::<u32>().ok());
        } else if let Some(rest) = line.strip_prefix("Groups:") {
            groups = rest
                .split_whitespace()
                .filter_map(|value| value.parse::<u32>().ok())
                .collect();
        }
    }
    Some((uid?, gid?, groups))
}

/// True when `path` exists and the current process may execute it,
/// matching bash `[ -x path ]` (POSIX `access(X_OK)`) for regular files.
pub fn is_executable(path: &Path) -> bool {
    let meta = match fs::metadata(path) {
        Ok(meta) if meta.is_file() => meta,
        _ => return false,
    };
    let mode = meta.mode();
    let (euid, egid, groups) = match effective_ids() {
        Some((euid, egid, groups)) => (*euid, *egid, groups.as_slice()),
        // Without /proc, fall back to the broad any-execute-bit check.
        None => return mode & 0o111 != 0,
    };
    if euid == 0 {
        // Root needs at least one execute bit on a regular file.
        return mode & 0o111 != 0;
    }
    if meta.uid() == euid {
        return mode & 0o100 != 0;
    }
    if meta.gid() == egid || groups.contains(&meta.gid()) {
        return mode & 0o010 != 0;
    }
    mode & 0o001 != 0
}

/// Run `program args`, capturing stdout and stderr (stderr is discarded by
/// callers, matching the scripts' `2>/dev/null`).  Spawn errors are `Err`.
pub fn output(program: &str, args: &[&str]) -> io::Result<Output> {
    Command::new(program).args(args).output()
}

/// bash `$(command ...)` semantics: `Some(stdout)` with trailing newlines
/// stripped when the command ran and exited 0, `None` otherwise.
pub fn output_ok(program: &str, args: &[&str]) -> Option<String> {
    let out = output(program, args).ok()?;
    if !out.status.success() {
        return None;
    }
    Some(strip_trailing_newlines(&String::from_utf8_lossy(&out.stdout)))
}

/// bash `$(command ... || true)` semantics: stdout with trailing newlines
/// stripped regardless of the exit status (empty when the spawn failed).
pub fn output_any(program: &str, args: &[&str]) -> String {
    match output(program, args) {
        Ok(out) => strip_trailing_newlines(&String::from_utf8_lossy(&out.stdout)),
        Err(_) => String::new(),
    }
}

/// Command substitution strips *all* trailing newlines, not just one.
fn strip_trailing_newlines(s: &str) -> String {
    s.trim_end_matches('\n').to_string()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn strip_trailing_newlines_matches_command_substitution() {
        assert_eq!(strip_trailing_newlines("a\n\n\n"), "a");
        assert_eq!(strip_trailing_newlines("a"), "a");
        assert_eq!(strip_trailing_newlines(""), "");
        // Only newlines are stripped; a trailing carriage return stays.
        assert_eq!(strip_trailing_newlines("a\r\n"), "a\r");
    }

    #[test]
    fn have_cmd_finds_coreutils_and_misses_bogus_names() {
        assert!(have_cmd("sh"));
        assert!(!have_cmd("definitely-not-a-real-program-xyz"));
    }

    #[test]
    fn have_cmd_checks_path_only_for_bare_names() {
        // A path containing '/' is checked directly instead of via PATH.
        assert!(have_cmd("/bin/sh"));
        assert!(!have_cmd("/nonexistent/dir/tool"));
    }
}
