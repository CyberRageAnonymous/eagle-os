//! eagle-wallpaper-init - seed Eagle OS wallpaper settings for the
//! current X11 outputs and workspaces.  Safe to run repeatedly: existing
//! properties (including a user's own wallpaper choice) are never
//! overwritten.  Every failure path exits 0, like the bash original.

use std::env;
use std::fs::File;
use std::process;
use std::thread;
use std::time::Duration;

use eagle_tools::cmd;
use eagle_tools::wallpaper;
use eagle_tools::xfconf;
use eagle_tools::xrandr;

const CHANNEL: &str = "xfce4-desktop";
const WM_CHANNEL: &str = "xfwm4";
const WORKSPACE_COUNT_PROP: &str = "/general/workspace_count";

fn log(message: &str) {
    eprintln!("[eagle-wallpaper] {message}");
}

/// bash `[ -r "$WALLPAPER" ]`.
fn readable(path: &str) -> bool {
    File::open(path).is_ok()
}

fn list_props() -> Option<String> {
    cmd::output_ok("xfconf-query", &["-c", CHANNEL, "-l"])
}

fn main() {
    let wallpaper = wallpaper::wallpaper_path();

    if !readable(&wallpaper) {
        log(&format!("missing {wallpaper}"));
        process::exit(0);
    }
    // This seeder drives X11 outputs with xrandr; under Wayland leave the
    // connector-specific keys to xfdesktop instead of guessing "screen".
    if env::var_os("XDG_SESSION_TYPE")
        .map(|value| value.to_string_lossy() == "wayland")
        .unwrap_or(false)
    {
        process::exit(0);
    }
    if !cmd::have_cmd("xfconf-query") || !cmd::have_cmd("xrandr") {
        process::exit(0);
    }

    // xfconfd is normally already running by the time the desktop client
    // starts; probe up to 10 times with 100 ms pauses.
    for _ in 0..10 {
        let probing = cmd::output("xfconf-query", &["-c", CHANNEL, "-l"])
            .map(|output| output.status.success())
            .unwrap_or(false);
        if probing {
            break;
        }
        thread::sleep(Duration::from_millis(100));
    }
    // After the probe, one more listing decides whether we can continue.
    let props = match list_props() {
        Some(props) => props,
        None => process::exit(0),
    };

    let raw_workspaces = cmd::output_any(
        "xfconf-query",
        &["-c", WM_CHANNEL, "-p", WORKSPACE_COUNT_PROP, "-v"],
    );
    let workspaces = xfconf::workspace_count(&raw_workspaces);

    let xrandr_query = match cmd::output("xrandr", &["--query"]) {
        Ok(output) => String::from_utf8_lossy(&output.stdout).into_owned(),
        Err(_) => String::new(),
    };
    let mut outputs = xrandr::connected_outputs(&xrandr_query);
    if outputs.is_empty() {
        outputs.push("screen".to_string());
    }

    for output in &outputs {
        if !xfconf::valid_output(output) {
            continue;
        }
        for workspace in 0..workspaces {
            let base = xfconf::workspace_base(output, workspace);
            if xfconf::props_have_setting(&props, &base) {
                continue;
            }
            let created = cmd::output(
                "xfconf-query",
                &[
                    "-c",
                    CHANNEL,
                    "-p",
                    &format!("{base}/last-image"),
                    "-n",
                    "-t",
                    "string",
                    "-s",
                    &wallpaper,
                ],
            )
            .map(|output| output.status.success())
            .unwrap_or(false);
            if created {
                log(&format!("seeded {base}"));
            }
        }
    }

    // Do not let a future xfdesktop migration reset the seeded values.
    if !xfconf::has_migration_marker(&props) {
        let _ = cmd::output(
            "xfconf-query",
            &[
                "-c",
                CHANNEL,
                "-p",
                xfconf::MIGRATION_PROP,
                "-n",
                "-t",
                "uint",
                "-s",
                "1",
            ],
        );
    }

    process::exit(0);
}
