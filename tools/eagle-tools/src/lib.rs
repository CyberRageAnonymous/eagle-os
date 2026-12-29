//! Shared logic for the Eagle OS helper binaries.
//!
//! Everything in this crate is `std`-only so the tools build offline with
//! the Debian trixie toolchain (rustc >= 1.75) and need no vendored crates.

pub mod cmd;
pub mod osrelease;
pub mod seeder;
pub mod sha256;
pub mod sysinfo;
pub mod wallpaper;
pub mod xrandr;
pub mod xfconf;
