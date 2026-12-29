//! eagle-wallpaper-init - seed Eagle OS wallpaper settings for the
//! current X11 outputs and workspaces.  Safe to run repeatedly: existing
//! properties (including a user's own wallpaper choice) are never
//! overwritten.  Every failure path exits 0, like the bash original.

use std::process;

fn main() {
    eagle_tools::seeder::seed();
    process::exit(0);
}
