//! Wallpaper seeding decisions shared by eagle-wallpaper-init (and its
//! regression tests).

/// Default wallpaper path used by the bash helper.
pub const DEFAULT_WALLPAPER: &str = "/usr/share/backgrounds/eagle/eagle-wallpaper.png";

/// Environment variable that overrides [`DEFAULT_WALLPAPER`] so the
/// regression harness can point the seeder at a temporary file instead of
/// patching the script (or writing to /usr/share).
pub const WALLPAPER_ENV: &str = "EAGLE_WALLPAPER";

/// Resolve the wallpaper path: `EAGLE_WALLPAPER` when set to a non-empty
/// value, otherwise the system default.
pub fn wallpaper_path() -> String {
    match std::env::var_os(WALLPAPER_ENV) {
        Some(value) if !value.is_empty() => value.to_string_lossy().into_owned(),
        _ => DEFAULT_WALLPAPER.to_string(),
    }
}

/// Every property the seeder may need to create for one run, in order:
/// `last-image` for each workspace of each valid connected output.
pub fn seed_targets(outputs: &[String], workspaces: usize) -> Vec<String> {
    outputs
        .iter()
        .filter(|output| crate::xfconf::valid_output(output))
        .flat_map(|output| crate::xfconf::workspace_bases(output, workspaces))
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::xfconf;

    #[test]
    fn wallpaper_path_prefers_the_env_override() {
        // Env-dependent: set/unset around the check.
        std::env::remove_var(WALLPAPER_ENV);
        assert_eq!(wallpaper_path(), DEFAULT_WALLPAPER);

        std::env::set_var(WALLPAPER_ENV, "/tmp/wall.png");
        assert_eq!(wallpaper_path(), "/tmp/wall.png");

        // An empty override falls back to the default (like `:-` in bash).
        std::env::set_var(WALLPAPER_ENV, "");
        assert_eq!(wallpaper_path(), DEFAULT_WALLPAPER);
        std::env::remove_var(WALLPAPER_ENV);
    }

    #[test]
    fn seed_targets_covers_connected_outputs_and_skips_invalid_ones() {
        let outputs = vec![
            "eDP-1".to_string(),
            "HDMI-1".to_string(),
            "bad/name".to_string(),
            "".to_string(),
        ];
        let targets = seed_targets(&outputs, 2);
        assert_eq!(
            targets,
            vec![
                "/backdrop/screen0/monitoreDP-1/workspace0",
                "/backdrop/screen0/monitoreDP-1/workspace1",
                "/backdrop/screen0/monitorHDMI-1/workspace0",
                "/backdrop/screen0/monitorHDMI-1/workspace1",
            ]
        );
    }

    #[test]
    fn seed_targets_respects_the_clamped_workspace_count() {
        let outputs = vec!["eDP-1".to_string()];
        let count = xfconf::workspace_count("99");
        assert_eq!(count, 12);
        let targets = seed_targets(&outputs, count);
        assert_eq!(targets.len(), 12);
        assert_eq!(
            targets.last().unwrap(),
            "/backdrop/screen0/monitoreDP-1/workspace11"
        );
    }
}
