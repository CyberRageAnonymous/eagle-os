//! Minimal `/etc/os-release` parsing, mirroring the bash helper:
//! `while IFS='=' read -r key value` plus a two-step unquote.

use std::fs;

/// Used when `/etc/os-release` is missing or has no `NAME=`.
pub const DEFAULT_NAME: &str = "Eagle OS";

#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct OsRelease {
    pub name: String,
    pub version: String,
    pub version_id: String,
    pub pretty_name: String,
}

/// bash: `value=${value%\"}` then `value=${value#\"}`  - strip one trailing
/// quote first, then one leading quote.
pub fn unquote(value: &str) -> &str {
    let value = value.strip_suffix('"').unwrap_or(value);
    value.strip_prefix('"').unwrap_or(value)
}

/// Parse os-release content.  Unknown keys and comments are ignored; only
/// `NAME`, `VERSION`, `VERSION_ID` and `PRETTY_NAME` are read.
pub fn parse(text: &str) -> OsRelease {
    let mut release = OsRelease::default();
    for line in text.lines() {
        let (key, value) = match line.split_once('=') {
            Some(pair) => pair,
            None => continue,
        };
        match key {
            "NAME" => release.name = unquote(value).to_string(),
            "VERSION" => release.version = unquote(value).to_string(),
            "VERSION_ID" => release.version_id = unquote(value).to_string(),
            "PRETTY_NAME" => release.pretty_name = unquote(value).to_string(),
            _ => {}
        }
    }
    release
}

/// Read `/etc/os-release` and apply the bash fallbacks: `NAME` defaults to
/// "Eagle OS" and `PRETTY_NAME` becomes `NAME[ VERSION_ID]` when empty.
pub fn load() -> OsRelease {
    let mut release = fs::read("/etc/os-release")
        .map(|bytes| parse(&String::from_utf8_lossy(&bytes)))
        .unwrap_or_default();
    if release.name.is_empty() {
        release.name = DEFAULT_NAME.to_string();
    }
    if release.pretty_name.is_empty() {
        if release.version_id.is_empty() {
            release.pretty_name = release.name.clone();
        } else {
            release.pretty_name = format!("{} {}", release.name, release.version_id);
        }
    }
    release
}

impl OsRelease {
    /// Identity line for the fallback ASCII logo.  The bash helper now
    /// prints `${OS_PRETTY:-...}`, so `PRETTY_NAME` wins; when it is
    /// missing we build `NAME VERSION` / `NAME VERSION_ID` / `NAME`.
    /// Nothing is hardcoded, so the branding version always comes from
    /// os-release.
    pub fn logo_identity(&self) -> String {
        if !self.pretty_name.is_empty() {
            return self.pretty_name.clone();
        }
        if !self.version.is_empty() {
            return format!("{} {}", self.name, self.version);
        }
        if !self.version_id.is_empty() {
            return format!("{} {}", self.name, self.version_id);
        }
        self.name.clone()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const EAGLE_OS_RELEASE: &str = "\
NAME=\"Eagle OS\"
VERSION=\"1.0 (Genesis)\"
ID=eagle
ID_LIKE=debian
VERSION_ID=\"1.0\"
VERSION_CODENAME=genesis
PRETTY_NAME=\"Eagle OS 1.0 (Genesis)\"
";

    #[test]
    fn unquote_strips_one_trailing_then_one_leading_quote() {
        assert_eq!(unquote("\"Eagle OS\""), "Eagle OS");
        assert_eq!(unquote("Eagle OS"), "Eagle OS");
        assert_eq!(unquote("\"Eagle OS"), "Eagle OS");
        assert_eq!(unquote("Eagle OS\""), "Eagle OS");
        assert_eq!(unquote("\"\""), "");
        assert_eq!(unquote(""), "");
    }

    #[test]
    fn parse_reads_branding_values() {
        let release = parse(EAGLE_OS_RELEASE);
        assert_eq!(release.name, "Eagle OS");
        assert_eq!(release.version, "1.0 (Genesis)");
        assert_eq!(release.version_id, "1.0");
        assert_eq!(release.pretty_name, "Eagle OS 1.0 (Genesis)");
    }

    #[test]
    fn parse_ignores_comments_unknown_keys_and_unquoted_values() {
        let release = parse("# comment\nID=eagle\nNAME=Kali GNU/Linux\nPRETTY_NAME=Kali\n");
        assert_eq!(release.name, "Kali GNU/Linux");
        assert_eq!(release.pretty_name, "Kali");
        assert_eq!(release.version_id, "");
    }

    #[test]
    fn parse_handles_values_with_equals_signs() {
        let release = parse("PRETTY_NAME=\"A = B\"\n");
        assert_eq!(release.pretty_name, "A = B");
    }

    #[test]
    fn empty_pretty_name_falls_back_to_name_and_version_id() {
        let mut release = parse("NAME=\"Eagle OS\"\nVERSION_ID=\"1.0\"\n");
        // Reproduce the load() fallback on a parsed struct.
        assert_eq!(release.pretty_name, "");
        if release.name.is_empty() {
            release.name = DEFAULT_NAME.to_string();
        }
        if release.pretty_name.is_empty() {
            release.pretty_name = if release.version_id.is_empty() {
                release.name.clone()
            } else {
                format!("{} {}", release.name, release.version_id)
            };
        }
        assert_eq!(release.pretty_name, "Eagle OS 1.0");
    }

    #[test]
    fn defaults_when_os_release_is_missing() {
        let release = OsRelease::default();
        assert_eq!(release.name, "");
        // load() would have set the name; logo_identity on defaults has no
        // version to show.
        assert_eq!(release.logo_identity(), "");
    }

    #[test]
    fn logo_identity_prefers_pretty_name_then_version_then_name() {
        // PRETTY_NAME present (what the bash `${OS_PRETTY:-...}` prints).
        let release = parse(EAGLE_OS_RELEASE);
        assert_eq!(release.logo_identity(), "Eagle OS 1.0 (Genesis)");

        // No PRETTY_NAME: build it from NAME + VERSION.
        let release = parse("NAME=\"Eagle OS\"\nVERSION=\"2.0 (Genesis)\"\n");
        assert_eq!(release.logo_identity(), "Eagle OS 2.0 (Genesis)");

        // No VERSION either: NAME + VERSION_ID.
        let release = parse("NAME=\"Eagle OS\"\nVERSION_ID=\"2.5\"\n");
        assert_eq!(release.logo_identity(), "Eagle OS 2.5");

        // Only a name.
        let release = parse("NAME=\"Eagle OS\"\n");
        assert_eq!(release.logo_identity(), "Eagle OS");
    }
}
