//! End-to-end smoke tests for the four binaries (run by `cargo test`).

use std::process::Command;

fn eagle_info() -> Command {
    Command::new(env!(concat!("CARGO_BIN_EXE_", "eagle-info")))
}

fn eagle_wallpaper_init() -> Command {
    Command::new(env!(concat!("CARGO_BIN_EXE_", "eagle-wallpaper-init")))
}

fn eagle_trust_launchers() -> Command {
    Command::new(env!(concat!("CARGO_BIN_EXE_", "eagle-trust-launchers")))
}

#[test]
fn help_prints_usage_and_exits_zero() {
    let output = eagle_info().arg("--help").output().unwrap();
    assert_eq!(output.status.code(), Some(0));
    assert_eq!(
        String::from_utf8_lossy(&output.stdout),
        "Usage: eagle-info [--boot-greeting]\n"
    );
    assert!(output.stderr.is_empty());

    let output = eagle_info().arg("-h").output().unwrap();
    assert_eq!(output.status.code(), Some(0));
    assert_eq!(
        String::from_utf8_lossy(&output.stdout),
        "Usage: eagle-info [--boot-greeting]\n"
    );
}

#[test]
fn unknown_option_goes_to_stderr_with_exit_2() {
    let output = eagle_info().arg("--bogus").output().unwrap();
    assert_eq!(output.status.code(), Some(2));
    assert!(output.stdout.is_empty());
    assert_eq!(
        String::from_utf8_lossy(&output.stderr),
        "Unknown option: --bogus\n"
    );
}

#[test]
fn boot_greeting_reports_the_dynamic_version() {
    let output = eagle_info().arg("--boot-greeting").output().unwrap();
    assert_eq!(output.status.code(), Some(0));
    let stdout = String::from_utf8_lossy(&output.stdout);
    assert!(stdout.starts_with("Eagle OS"), "got: {stdout}");
    assert!(stdout.contains("Run eagle-info for system details."));
    // Piped stdout is not a TTY, so no ANSI escapes may appear.
    assert!(!stdout.contains('\x1b'), "colors leaked into a pipe: {stdout}");
}

#[test]
fn full_report_has_the_expected_rows_and_no_colors_when_piped() {
    let output = eagle_info().output().unwrap();
    assert_eq!(output.status.code(), Some(0));
    let stdout = String::from_utf8_lossy(&output.stdout);
    for label in ["OS", "Kernel", "Uptime", "CPU", "Memory", "Disk /", "Session"] {
        // Rows are `%-9s `: at least one space after the padded label.
        assert!(
            stdout.contains(&format!("{label:<9} ")),
            "missing row {label:?} in:\n{stdout}"
        );
    }
    assert!(!stdout.contains('\x1b'), "colors leaked into a pipe");
    // Ends with the trailing blank line the bash script prints.
    assert!(stdout.ends_with("\n\n"));
}

#[test]
fn empty_first_argument_runs_the_normal_report() {
    let output = eagle_info().arg("").output().unwrap();
    assert_eq!(output.status.code(), Some(0));
    assert!(String::from_utf8_lossy(&output.stdout).contains("Kernel"));
}

#[test]
fn wallpaper_init_logs_missing_wallpaper_and_exits_zero() {
    let output = eagle_wallpaper_init()
        .env("EAGLE_WALLPAPER", "/nonexistent-eagle-test/wallpaper.png")
        .env_remove("XDG_SESSION_TYPE")
        .output()
        .unwrap();
    assert_eq!(output.status.code(), Some(0));
    assert_eq!(
        String::from_utf8_lossy(&output.stderr),
        "[eagle-wallpaper] missing /nonexistent-eagle-test/wallpaper.png\n"
    );
}

#[test]
fn wallpaper_init_skips_wayland_sessions_silently() {
    let output = eagle_wallpaper_init()
        .env("EAGLE_WALLPAPER", concat!(env!("CARGO_MANIFEST_DIR"), "/Cargo.toml"))
        .env("XDG_SESSION_TYPE", "wayland")
        .output()
        .unwrap();
    assert_eq!(output.status.code(), Some(0));
    assert!(
        output.stderr.is_empty(),
        "wayland run must be silent: {}",
        String::from_utf8_lossy(&output.stderr)
    );
}

#[test]
fn wallpaper_init_exits_zero_without_xfconf_query() {
    // An empty PATH means `command -v xfconf-query` fails: exit 0 silently.
    let output = eagle_wallpaper_init()
        .env("EAGLE_WALLPAPER", concat!(env!("CARGO_MANIFEST_DIR"), "/Cargo.toml"))
        .env("XDG_SESSION_TYPE", "x11")
        .env("PATH", "/nonexistent-eagle-test/bin")
        .output()
        .unwrap();
    assert_eq!(output.status.code(), Some(0));
    assert!(
        output.stderr.is_empty(),
        "missing-tool run must be silent: {}",
        String::from_utf8_lossy(&output.stderr)
    );
}

#[test]
fn trust_launchers_exits_zero_outside_the_live_session() {
    // Empty HOME fails the `[ -n "$HOME" ] && [ -d "$HOME/Desktop" ]`
    // gate regardless of whether /run/live/medium exists on this host.
    let output = eagle_trust_launchers().env("HOME", "").output().unwrap();
    assert_eq!(output.status.code(), Some(0));
    assert!(output.stderr.is_empty());
}

#[test]
fn xfdesktop_wrapper_falls_back_when_the_target_is_missing() {
    // Only meaningful on hosts without /usr/bin/xfdesktop; otherwise the
    // wrapper would really start a desktop session.
    if std::path::Path::new("/usr/bin/xfdesktop").exists() {
        return;
    }
    let output = Command::new(env!(concat!("CARGO_BIN_EXE_", "eagle-xfdesktop")))
        .arg("--smoke-test")
        .output()
        .unwrap();
    assert_eq!(output.status.code(), Some(127));
    assert!(String::from_utf8_lossy(&output.stderr).contains("/usr/bin/xfdesktop"));
}
