//! Formatting and parsing helpers for the system facts eagle-info shows.

/// bash `human_kib`: KiB -> `MiB`, or `X.Y GiB` above 1024 MiB with the
/// first decimal digit truncated (integer arithmetic, like the script).
pub fn human_kib(kib: i64) -> String {
    let mib = kib / 1024;
    if mib >= 1024 {
        format!("{}.{} GiB", mib / 1024, (mib % 1024) * 10 / 1024)
    } else {
        format!("{mib} MiB")
    }
}

/// Format `/proc/uptime` content: `12345.67 23456.78` -> `3h 25m`.
/// Unreadable/empty input (the caller passes an empty string) gives `0h 0m`.
pub fn uptime_human(proc_uptime: &str) -> String {
    let up: i64 = proc_uptime
        .split_whitespace()
        .next()
        .and_then(|first| first.split('.').next())
        .and_then(|secs| secs.parse().ok())
        .unwrap_or(0);
    let days = up / 86_400;
    let hours = (up % 86_400) / 3_600;
    let minutes = (up % 3_600) / 60;
    if days > 0 {
        format!("{days}d {hours}h {minutes}m")
    } else {
        format!("{hours}h {minutes}m")
    }
}

/// First `model name` line of /proc/cpuinfo, `unknown` when absent  -
/// including the exact bash quirks (text after the first `": "`; a
/// matching line without `": "` is used verbatim, and an empty result
/// becomes `unknown`).
pub fn cpu_model(cpuinfo: &str) -> String {
    for line in cpuinfo.lines() {
        if line.starts_with("model name") {
            let model = match line.find(": ") {
                Some(idx) => &line[idx + 2..],
                None => line,
            };
            if model.is_empty() {
                return "unknown".to_string();
            }
            return model.to_string();
        }
    }
    "unknown".to_string()
}

#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
pub struct MemInfo {
    pub total: i64,
    pub available: i64,
    pub free: i64,
}

/// Parse the three fields eagle-info reads from /proc/meminfo; missing
/// keys stay 0 exactly like the bash defaults.
pub fn parse_meminfo(meminfo: &str) -> MemInfo {
    let mut info = MemInfo::default();
    for line in meminfo.lines() {
        let mut fields = line.split_whitespace();
        let (key, value) = match (fields.next(), fields.next()) {
            (Some(key), Some(value)) => (key, value),
            _ => continue,
        };
        let parsed = value.parse::<i64>().ok();
        match key {
            "MemTotal:" => info.total = parsed.unwrap_or(0),
            "MemAvailable:" => info.available = parsed.unwrap_or(0),
            "MemFree:" => info.free = parsed.unwrap_or(0),
            _ => {}
        }
    }
    info
}

/// bash `memory_usage`: `used used of total`, or `unknown` when the total
/// is unreadable/zero.
pub fn memory_usage(info: &MemInfo) -> String {
    if info.total <= 0 {
        return "unknown".to_string();
    }
    let mut available = info.available;
    if available <= 0 {
        available = info.free;
    }
    let used = info.total - available;
    format!("{} used of {}", human_kib(used), human_kib(info.total))
}

/// bash `disk_usage`: last line of `df -hP /` -> `used used of size (pct)`.
/// `df_stdout` is the raw stdout (the script pipes through `tail -n 1`,
/// which succeeds even when `df` fails, so the exit status is ignored).
pub fn disk_usage(df_stdout: &str) -> String {
    let last = match df_stdout.lines().last() {
        Some(line) => line,
        None => return "unknown".to_string(),
    };
    let fields: Vec<&str> = last.split_whitespace().collect();
    if fields.len() < 5 {
        return "unknown".to_string();
    }
    format!("{} used of {} ({})", fields[2], fields[1], fields[4])
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn human_kib_matches_bash_arithmetic() {
        assert_eq!(human_kib(0), "0 MiB");
        assert_eq!(human_kib(512 * 1024), "512 MiB");
        assert_eq!(human_kib(1023 * 1024), "1023 MiB");
        assert_eq!(human_kib(1024 * 1024), "1.0 GiB");
        // 1600 MiB -> "1.5 GiB" ((1600 % 1024) * 10 / 1024 == 5).
        assert_eq!(human_kib(1600 * 1024), "1.5 GiB");
        // The first decimal digit is truncated, never rounded: 1024.99
        // MiB worth of KiB is "1.9 GiB", not "2.0 GiB".
        assert_eq!(human_kib(2044 * 1024), "1.9 GiB");
        assert_eq!(human_kib(1536 * 1024), "1.5 GiB");
        assert_eq!(human_kib(3 * 1024 * 1024 + 512 * 1024), "3.5 GiB");
    }

    #[test]
    fn uptime_human_formats_days_and_hours() {
        assert_eq!(uptime_human("0.00 0.00"), "0h 0m");
        assert_eq!(uptime_human("3661.5 100.0"), "1h 1m");
        assert_eq!(uptime_human("86399.9 1.0"), "23h 59m");
        assert_eq!(uptime_human("86400.0 1.0"), "1d 0h 0m");
        assert_eq!(uptime_human("90061.12 1.0"), "1d 1h 1m");
        // Truncated to whole seconds before the math, like `${up%%.*}`.
        assert_eq!(uptime_human("59.99 0.0"), "0h 0m");
        assert_eq!(uptime_human(""), "0h 0m");
        assert_eq!(uptime_human("garbage"), "0h 0m");
    }

    #[test]
    fn cpu_model_reads_first_model_name_line() {
        let cpuinfo = "processor\t: 0\nmodel name\t: Intel(R) Core(TM) i7\nflags\n";
        assert_eq!(cpu_model(cpuinfo), "Intel(R) Core(TM) i7");

        let cpuinfo = "processor : 0\nmodel name : Weird CPU\nmodel name : Second\n";
        assert_eq!(cpu_model(cpuinfo), "Weird CPU");

        // Matching line without ": " is used verbatim (bash `${line#*: }`
        // leaves the line unchanged when the pattern does not match).
        assert_eq!(cpu_model("model name\n"), "model name");
        // Empty model after the separator falls back to `unknown`.
        assert_eq!(cpu_model("model name: \n"), "unknown");
        // No match at all -> unknown, including unreadable /proc/cpuinfo.
        assert_eq!(cpu_model(""), "unknown");
        assert_eq!(cpu_model("Processor\t: ARMv7\n"), "unknown");
    }

    #[test]
    fn meminfo_parses_the_three_keys() {
        let meminfo = "MemTotal:       16384000 kB\nMemFree:         1024000 kB\n\
                       MemAvailable:    8192000 kB\nBuffers:          123 kB\n";
        let info = parse_meminfo(meminfo);
        assert_eq!(
            info,
            MemInfo {
                total: 16_384_000,
                available: 8_192_000,
                free: 1_024_000
            }
        );
    }

    #[test]
    fn memory_usage_prefers_available_and_falls_back_to_free() {
        let info = MemInfo {
            total: 16_384_000,
            available: 8_192_000,
            free: 1_024_000,
        };
        assert_eq!(memory_usage(&info), "7.8 GiB used of 15.6 GiB");

        // No MemAvailable: fall back to MemFree.
        let info = MemInfo {
            total: 2048 * 1024,
            available: 0,
            free: 512 * 1024,
        };
        assert_eq!(memory_usage(&info), "1.5 GiB used of 2.0 GiB");

        // Unreadable meminfo -> unknown.
        assert_eq!(memory_usage(&MemInfo::default()), "unknown");
    }

    #[test]
    fn disk_usage_reads_the_last_df_line() {
        let df = "Filesystem     Size  Used Avail Use% Mounted on\n\
                  ufs             19G   11G  7.2G  61% /\n";
        assert_eq!(disk_usage(df), "11G used of 19G (61%)");

        // df failed: empty stdout (tail still exits 0) -> unknown.
        assert_eq!(disk_usage(""), "unknown");
        // Malformed/truncated output -> unknown rather than a panic.
        assert_eq!(disk_usage("df: /: Permission denied\n"), "unknown");
    }
}
