//! eagle-info - system information for Eagle OS.
//!
//! Drop-in replacement for the original bash helper: same options, same
//! row layout, same colour rules (ANSI only on a TTY with NO_COLOR unset
//! and TERM != dumb), and the same fallbacks when a proc file or command
//! is unavailable.

use std::env;
use std::fs;
use std::io::{self, IsTerminal, Write};
use std::process;

use eagle_tools::cmd;
use eagle_tools::osrelease::{self, OsRelease};
use eagle_tools::sysinfo;

struct Palette {
    amber: &'static str,
    cyan: &'static str,
    muted: &'static str,
    reset: &'static str,
}

const PLAIN: Palette = Palette {
    amber: "",
    cyan: "",
    muted: "",
    reset: "",
};

const COLORED: Palette = Palette {
    amber: "\x1b[38;5;208m",
    cyan: "\x1b[38;5;45m",
    muted: "\x1b[38;5;245m",
    reset: "\x1b[0m",
};

/// bash: `[ -t 1 ] && [ -z "${NO_COLOR:-}" ] && [ "${TERM:-dumb}" != "dumb" ]`.
fn palette() -> Palette {
    let tty = io::stdout().is_terminal();
    // NO_COLOR counts when it is set *and* non-empty (`[ -z ]` passes for
    // an unset or empty value).
    let no_color = match env::var_os("NO_COLOR") {
        None => false,
        Some(value) => !value.is_empty(),
    };
    // `${TERM:-dumb}`: unset or empty TERM behaves like "dumb".
    let term_ok = match env::var_os("TERM") {
        Some(term) => {
            let term = term.to_string_lossy();
            !term.is_empty() && term != "dumb"
        }
        None => false,
    };
    if tty && !no_color && term_ok {
        COLORED
    } else {
        PLAIN
    }
}

/// Fallback ASCII art: byte-for-byte the bash `print_logo` lines, except
/// the version line, which is built from os-release instead of a
/// hardcoded identity.
fn fallback_logo(release: &OsRelease) -> Vec<String> {
    let mut lines: Vec<String> = [
        r"  _____    _    ____ _     _____   ___  ____  ",
        r" | ____|  / \  / ___| |   | ____| / _ \/ ___| ",
        r" |  _|   / _ \| |  _| |   |  _|  | | | \___ \ ",
        r" | |___ / ___ \ |_| | |___| |___ | |_| |___) |",
        r" |_____/_/   \_\____|_____|_____| \___/|____/ ",
    ]
    .iter()
    .map(|line| line.to_string())
    .collect();
    lines.push(format!("            {}", release.logo_identity()));
    lines
}

/// `row()`: label left-padded to 9 columns, then the value.
fn row(out: &mut String, palette: &Palette, label: &str, value: &str) {
    out.push_str(palette.muted);
    out.push_str(&format!("{label:<9}"));
    out.push_str(palette.reset);
    out.push(' ');
    out.push_str(value);
    out.push('\n');
}

/// First non-empty value among the session desktop variables, like
/// bash `${A:-${B:-${C:-unknown}}}`.
fn session_name() -> String {
    ["XDG_CURRENT_DESKTOP", "XDG_SESSION_DESKTOP", "DESKTOP_SESSION"]
        .iter()
        .find_map(|key| {
            env::var_os(key)
                .filter(|value| !value.is_empty())
                .map(|value| value.to_string_lossy().into_owned())
        })
        .unwrap_or_else(|| "unknown".to_string())
}

/// `ip -o -4 addr show scope global` -> `iface: addr` lines, with the
/// `hostname -I` fallback used only when `ip` itself is missing.
fn ip_addresses() -> Vec<String> {
    if cmd::have_cmd("ip") {
        let output = match cmd::output("ip", &["-o", "-4", "addr", "show", "scope", "global"]) {
            Ok(output) => output,
            Err(_) => return Vec::new(),
        };
        let text = String::from_utf8_lossy(&output.stdout);
        text.lines()
            .filter_map(|line| {
                let mut fields = line.split_whitespace();
                let _index = fields.next()?;
                let iface = fields.next()?;
                let proto = fields.next()?;
                let addr = fields.next()?;
                if iface == "lo" || proto != "inet" {
                    return None;
                }
                let addr = addr.split('/').next().unwrap_or(addr);
                Some(format!("{iface}: {addr}"))
            })
            .collect()
    } else if cmd::have_cmd("hostname") {
        // bash `$(hostname -I 2>/dev/null)` ignores the exit status.
        cmd::output_any("hostname", &["-I"])
            .split_whitespace()
            .map(String::from)
            .collect()
    } else {
        Vec::new()
    }
}

/// Write the whole report, dying quietly on SIGPIPE-equivalent errors so
/// `eagle-info | head` never panics.
fn write_out(text: &str) {
    let stdout = io::stdout();
    let mut handle = stdout.lock();
    let mut rest = text.as_bytes();
    while !rest.is_empty() {
        match handle.write(rest) {
            Ok(0) => process::exit(0),
            Ok(written) => rest = &rest[written..],
            Err(error) if error.kind() == io::ErrorKind::Interrupted => {}
            Err(error) if error.kind() == io::ErrorKind::BrokenPipe => process::exit(0),
            Err(error) => {
                eprintln!("eagle-info: {error}");
                process::exit(1);
            }
        }
    }
    if let Err(error) = handle.flush() {
        if error.kind() == io::ErrorKind::BrokenPipe {
            process::exit(0);
        }
        eprintln!("eagle-info: {error}");
        process::exit(1);
    }
}

fn main() {
    // Only argv[1] is inspected, exactly like the bash `case "${1:-}"`.
    let first = env::args_os().nth(1);
    let boot_greeting = match first {
        None => false,
        Some(arg) => match arg.to_string_lossy().as_ref() {
            "" => false,
            "--boot-greeting" => true,
            "-h" | "--help" => {
                println!("Usage: eagle-info [--boot-greeting]");
                process::exit(0);
            }
            other => {
                eprintln!("Unknown option: {other}");
                process::exit(2);
            }
        },
    };

    let release = osrelease::load();
    let palette = palette();

    if boot_greeting {
        let suffix = if release.version_id.is_empty() {
            String::new()
        } else {
            format!(" {}", release.version_id)
        };
        write_out(&format!(
            "{}Eagle OS{}{suffix}\n{}Run eagle-info for system details.{}\n",
            palette.amber, palette.reset, palette.cyan, palette.reset
        ));
        return;
    }

    let mut out = String::new();

    // Logo: /usr/share/eagle/ascii-logo.txt when readable, otherwise the
    // built-in art with the dynamic identity line.
    let mut printed_logo = false;
    if let Ok(bytes) = fs::read("/usr/share/eagle/ascii-logo.txt") {
        let text = String::from_utf8_lossy(&bytes);
        for line in text.lines() {
            out.push_str(palette.amber);
            out.push_str(line);
            out.push_str(palette.reset);
            out.push('\n');
        }
        printed_logo = true;
    }
    if !printed_logo {
        for line in fallback_logo(&release) {
            out.push_str(palette.amber);
            out.push_str(&line);
            out.push_str(palette.reset);
            out.push('\n');
        }
    }
    out.push('\n');

    let kernel = cmd::output_ok("uname", &["-r"]).unwrap_or_else(|| "unknown".to_string());
    let uptime = sysinfo::uptime_human(&fs::read_to_string("/proc/uptime").unwrap_or_default());
    let cpu = sysinfo::cpu_model(&fs::read_to_string("/proc/cpuinfo").unwrap_or_default());
    let memory = sysinfo::memory_usage(&sysinfo::parse_meminfo(
        &fs::read_to_string("/proc/meminfo").unwrap_or_default(),
    ));
    let disk = match cmd::output("df", &["-hP", "/"]) {
        Ok(output) => sysinfo::disk_usage(&String::from_utf8_lossy(&output.stdout)),
        Err(_) => "unknown".to_string(),
    };

    row(&mut out, &palette, "OS", &release.pretty_name);
    row(&mut out, &palette, "Kernel", &kernel);
    row(&mut out, &palette, "Uptime", &uptime);
    row(&mut out, &palette, "CPU", &cpu);
    row(&mut out, &palette, "Memory", &memory);
    row(&mut out, &palette, "Disk /", &disk);
    row(&mut out, &palette, "Session", &session_name());

    let addresses = ip_addresses();
    if addresses.is_empty() {
        row(&mut out, &palette, "Network", "none");
    } else {
        for (index, address) in addresses.iter().enumerate() {
            if index == 0 {
                row(&mut out, &palette, "Network", address);
            } else {
                // Continuation rows repeat the 9-wide empty label.
                row(&mut out, &palette, "", address);
            }
        }
    }
    out.push('\n');

    write_out(&out);
}
