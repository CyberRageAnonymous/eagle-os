//! xfconf property-list semantics for eagle-wallpaper-init: workspace
//! count parsing/clamping and the substring checks the bash `case`
//! patterns perform against `xfconf-query -c xfce4-desktop -l` output.

pub const DEFAULT_WORKSPACES: usize = 4;
pub const MIN_WORKSPACES: usize = 1;
pub const MAX_WORKSPACES: usize = 12;

/// The one-time xfdesktop migration marker property.
pub const MIGRATION_PROP: &str = "/last-settings-migration-version";

/// bash:
/// ```text
/// case "$workspaces" in ''|*[!0-9]*) workspaces=4 ;; esac
/// [ "$workspaces" -ge 1 ] || workspaces=1
/// [ "$workspaces" -le 12 ] || workspaces=12
/// ```
/// `raw` is the command-substitution result (trailing newlines already
/// stripped by `cmd::output_ok`/`output_any`).
pub fn workspace_count(raw: &str) -> usize {
    if raw.is_empty() || !raw.bytes().all(|b| b.is_ascii_digit()) {
        return DEFAULT_WORKSPACES;
    }
    // All digits: clamp into 1..=12.  Leading zeros are ignored so an
    // overlong zero-padded value still parses; a value too large for
    // `usize` mirrors bash, where `[ huge -ge 1 ]` errors and the `||`
    // fallback clamps it to 1.
    let digits = raw.trim_start_matches('0');
    if digits.is_empty() {
        return MIN_WORKSPACES;
    }
    match digits.parse::<usize>() {
        Ok(n) if n > MAX_WORKSPACES => MAX_WORKSPACES,
        Ok(n) if n < MIN_WORKSPACES => MIN_WORKSPACES,
        Ok(n) => n,
        Err(_) => MIN_WORKSPACES,
    }
}

/// bash `case "$output" in *[!A-Za-z0-9_.-]*|'') continue ;; esac`.
pub fn valid_output(output: &str) -> bool {
    !output.is_empty()
        && output
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'_' | b'.' | b'-'))
}

/// Property base for one output/workspace pair.
pub fn workspace_base(output: &str, workspace: usize) -> String {
    format!("/backdrop/screen0/monitor{output}/workspace{workspace}")
}

/// All workspace bases for an output, workspace 0..count.
pub fn workspace_bases(output: &str, workspaces: usize) -> Vec<String> {
    (0..workspaces)
        .map(|ws| workspace_base(output, ws))
        .collect()
}

/// bash:
/// ```text
/// case "$nlprops" in
///     *"$base/last-image"*|*"$base/image-style"*) ;;
///     *) seed ;;
/// esac
/// ```
/// A property already present (either the image path or a deliberate
/// image-style-only setting) means "do not seed".  Plain substring
/// matching keeps `workspace1` from matching inside `workspace10/...`
/// because the suffix (`/last-image`, `/image-style`) is part of the
/// needle.
pub fn props_have_setting(props: &str, base: &str) -> bool {
    props.contains(&format!("{base}/last-image"))
        || props.contains(&format!("{base}/image-style"))
}

/// bash `case "$nlprops" in *"/last-settings-migration-version"*)`.
pub fn has_migration_marker(props: &str) -> bool {
    props.contains(MIGRATION_PROP)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn workspace_count_defaults_and_clamps_like_bash() {
        assert_eq!(workspace_count(""), DEFAULT_WORKSPACES);
        assert_eq!(workspace_count("abc"), DEFAULT_WORKSPACES);
        assert_eq!(workspace_count("4x"), DEFAULT_WORKSPACES);
        assert_eq!(workspace_count("-1"), DEFAULT_WORKSPACES);
        assert_eq!(workspace_count(" 4"), DEFAULT_WORKSPACES);
        assert_eq!(workspace_count("4\n"), DEFAULT_WORKSPACES);
        assert_eq!(workspace_count("0"), MIN_WORKSPACES);
        assert_eq!(workspace_count("1"), 1);
        assert_eq!(workspace_count("4"), 4);
        assert_eq!(workspace_count("12"), MAX_WORKSPACES);
        assert_eq!(workspace_count("13"), MAX_WORKSPACES);
        assert_eq!(workspace_count("99"), MAX_WORKSPACES);
        // Leading zeros parse normally; absurdly long digit strings hit
        // bash's arithmetic overflow fallback and clamp to 1.
        assert_eq!(workspace_count("0000000000000000000000000000012"), 12);
        assert_eq!(workspace_count("99999999999999999999999999"), MIN_WORKSPACES);
    }

    #[test]
    fn valid_output_matches_the_bash_case_pattern() {
        assert!(valid_output("eDP-1"));
        assert!(valid_output("HDMI-1"));
        assert!(valid_output("DP-2.1"));
        assert!(valid_output("screen"));
        assert!(valid_output("Weird.Name_1-2"));
        assert!(!valid_output(""));
        assert!(!valid_output("bad/name"));
        assert!(!valid_output("has space"));
        assert!(!valid_output("tab\there"));
        assert!(!valid_output("semi;colon"));
    }

    #[test]
    fn workspace_base_builds_the_expected_property_path() {
        assert_eq!(
            workspace_base("eDP-1", 0),
            "/backdrop/screen0/monitoreDP-1/workspace0"
        );
        assert_eq!(
            workspace_base("HDMI-1", 3),
            "/backdrop/screen0/monitorHDMI-1/workspace3"
        );
        assert_eq!(
            workspace_bases("eDP-1", 3),
            vec![
                "/backdrop/screen0/monitoreDP-1/workspace0",
                "/backdrop/screen0/monitoreDP-1/workspace1",
                "/backdrop/screen0/monitoreDP-1/workspace2",
            ]
        );
    }

    #[test]
    fn props_have_setting_detects_last_image_and_image_style() {
        let props = "\
/backdrop/screen0/monitoreDP-1/workspace0/last-image
/backdrop/screen0/monitorHDMI-1/workspace2/image-style
";
        assert!(props_have_setting(
            props,
            "/backdrop/screen0/monitoreDP-1/workspace0"
        ));
        assert!(props_have_setting(
            props,
            "/backdrop/screen0/monitorHDMI-1/workspace2"
        ));
        assert!(!props_have_setting(
            props,
            "/backdrop/screen0/monitoreDP-1/workspace1"
        ));
        assert!(!props_have_setting(
            props,
            "/backdrop/screen0/monitorDP-1/workspace0"
        ));
    }

    #[test]
    fn props_have_setting_does_not_confuse_workspace1_and_workspace10() {
        // workspace10/last-image must not satisfy the workspace1 check
        // (the needle includes the `/last-image` suffix).
        let props = "/backdrop/screen0/monitoreDP-1/workspace10/last-image\n";
        assert!(!props_have_setting(
            props,
            "/backdrop/screen0/monitoreDP-1/workspace1"
        ));
        assert!(props_have_setting(
            props,
            "/backdrop/screen0/monitoreDP-1/workspace10"
        ));

        // The reverse: workspace1 must not mask workspace11.
        let props = "/backdrop/screen0/monitoreDP-1/workspace1/last-image\n";
        assert!(!props_have_setting(
            props,
            "/backdrop/screen0/monitoreDP-1/workspace11"
        ));
        assert!(props_have_setting(
            props,
            "/backdrop/screen0/monitoreDP-1/workspace1"
        ));
    }

    #[test]
    fn migration_marker_is_detected_anywhere_in_the_list() {
        assert!(!has_migration_marker("/general/workspace_count\n"));
        assert!(has_migration_marker(
            "/general/workspace_count\n/last-settings-migration-version\n"
        ));
        // Substring semantics: any property ending in the marker matches,
        // exactly like the bash `case` pattern.
        assert!(has_migration_marker("/x/last-settings-migration-version\n"));
    }
}
