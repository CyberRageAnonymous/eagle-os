//! eagle-xfdesktop - seed the wallpaper before xfdesktop opens the
//! desktop, then hand the process over so xfce4-session continues to
//! manage xfdesktop normally.

use std::env;
use std::io;
use std::path::Path;
use std::process::{self, Command};
use std::os::unix::process::CommandExt;

use eagle_tools::cmd;

const SEEDER: &str = "/usr/local/bin/eagle-wallpaper-init";
const XFDESKTOP: &str = "/usr/bin/xfdesktop";

fn main() {
    // bash: `[ -x ... ] && /usr/local/bin/eagle-wallpaper-init || true`
    if cmd::is_executable(Path::new(SEEDER)) {
        let _ = Command::new(SEEDER).status();
    }

    let mut command = Command::new(XFDESKTOP);
    command.args(env::args_os().skip(1));

    // Replace this process with xfdesktop so the session manager keeps
    // tracking the same PID.
    let exec_error = command.exec();

    // exec only fails when the binary cannot be started (missing file,
    // not executable, ...).  Fall back to spawning it and forwarding the
    // exit status instead of dying silently.
    match command.status() {
        Ok(status) => process::exit(status.code().unwrap_or(1)),
        Err(spawn_error) => {
            eprintln!("eagle-xfdesktop: exec {XFDESKTOP}: {exec_error}");
            eprintln!("eagle-xfdesktop: spawn {XFDESKTOP}: {spawn_error}");
            // bash exits 127 when `exec` cannot find the target and 126
            // for other failures such as EACCES or ENOEXEC.
            let code = if spawn_error.kind() == io::ErrorKind::NotFound {
                127
            } else {
                126
            };
            process::exit(code);
        }
    }
}
