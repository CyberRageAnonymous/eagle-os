//! Wallpaper seeding implementation shared by eagle-wallpaper-init and the
//! eagle-xfdesktop wrapper.  Every failure path returns normally so callers
//! keep exiting 0, matching the bash original.

use std::env;
use std::fs::File;
use std::thread;
use std::time::Duration;

use crate::cmd;
use crate::wallpaper;
use crate::xfconf;
use crate::xrandr;

const CHANNEL: &str = "xfce4-desktop";
const WM_CHANNEL: &str = "xfwm4";
const WORKSPACE_COUNT_PROP: &str = "/general/workspace_count";
const PROBE_ATTEMPTS: usize = 10;
const PROBE_DELAY_MS: u64 = 100;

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

/// Seed the wallpaper for every connected output and workspace.  Existing
/// properties (including a user's own wallpaper choice) are never overwritten.
pub fn seed() {
    let wallpaper = wallpaper::wallpaper_path();

    if !readable(&wallpaper) {
        log(&format!("missing {wallpaper}"));
        return;
    }
    // This seeder drives X11 outputs with xrandr; under Wayland leave the
    // connector-specific keys to xfdesktop instead of guessing "screen".
    if env::var_os("XDG_SESSION_TYPE")
        .map(|value| value.to_string_lossy() == "wayland")
        .unwrap_or(false)
    {
        return;
    }
    if !cmd::have_cmd("xfconf-query") || !cmd::have_cmd("xrandr") {
        return;
    }

    // xfconfd is normally already running by the time the desktop client
    // starts; probe up to 10 times with 100 ms pauses.  The successful probe
    // doubles as the property listing, so it is not queried a second time.
    let mut props = None;
    for attempt in 0..PROBE_ATTEMPTS {
        if let Some(listing) = list_props() {
            props = Some(listing);
            break;
        }
        if attempt + 1 < PROBE_ATTEMPTS {
            thread::sleep(Duration::from_millis(PROBE_DELAY_MS));
        }
    }
    let props = match props {
        Some(props) => props,
        None => return,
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
}
