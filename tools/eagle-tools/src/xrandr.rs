//! Parse `xrandr --query` output the way the bash helper does with
//! `awk '$2 == "connected" { print $1 }'`.

/// Output names of all connected connectors, in the order xrandr printed
/// them.  Whitespace runs separate awk fields, so lines with any leading
/// padding behave the same as awk.
pub fn connected_outputs(xrandr_query: &str) -> Vec<String> {
    xrandr_query
        .lines()
        .filter_map(|line| {
            let mut fields = line.split_whitespace();
            let name = fields.next()?;
            let state = fields.next()?;
            if state == "connected" {
                Some(name.to_string())
            } else {
                None
            }
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    // Same sample the repository regression harness feeds the helper.
    const SAMPLE: &str = "\
eDP-1 connected primary 1920x1080+0+0 (normal left inverted right x axis y axis) 344mm x 194mm
HDMI-1 connected 2560x1440+1920+0 (normal left inverted right x axis y axis) 597mm x 336mm
DP-1 disconnected (normal left inverted right x axis y axis)
";

    #[test]
    fn connected_outputs_only_names_connected_heads() {
        assert_eq!(connected_outputs(SAMPLE), vec!["eDP-1", "HDMI-1"]);
    }

    #[test]
    fn connected_outputs_ignores_unknown_disconnected_and_blank_lines() {
        let query = "\
eDP-1 connected (normal left inverted right x axis y axis)
eDP-1 disconnected (normal left inverted right x axis y axis)
HDMI-1 unknown primary2560x1440+0+0
VGA-1 connected (normal left inverted right)
";
        assert_eq!(connected_outputs(query), vec!["eDP-1", "VGA-1"]);
        assert!(connected_outputs("").is_empty());
        assert!(connected_outputs("\n\n").is_empty());
        // Lines with fewer than two awk fields produce nothing.
        assert!(connected_outputs("screen\n").is_empty());
    }

    #[test]
    fn connected_outputs_tolerates_extra_whitespace() {
        let query = "  DP-2   connected    1920x1080+0+0\n";
        assert_eq!(connected_outputs(query), vec!["DP-2"]);
    }
}
