//! Manual argument parsing for the helper CLI.
//!
//! Deliberately dependency-free (no clap): the surface is small, the contract
//! is fixed, and every failure must become a `bad_args` envelope rather than a
//! clap-style usage dump on stdout.

use std::path::PathBuf;

use crate::error::{Code, HelperError};

/// Parsed command line.
#[derive(Clone, Debug, PartialEq)]
pub enum Command {
    Version,
    Scan {
        timeout: u64,
        name: String,
    },
    Info {
        address: String,
        key_file: Option<PathBuf>,
        timeout: u64,
    },
    Features {
        address: String,
        key_file: PathBuf,
        changes: Vec<(u8, u8)>,
        timeout: u64,
    },
    Pair {
        address: String,
        key_file: PathBuf,
        timeout: u64,
    },
    Sync {
        address: String,
        key_file: PathBuf,
        db: PathBuf,
        timeout: u64,
    },
    Summary {
        db: PathBuf,
        tz_offset: f64,
    },
    HourlyHr {
        db: PathBuf,
        tz_offset: f64,
        days: u32,
    },
    LiveHr {
        workout: bool,
        address: String,
        key_file: Option<PathBuf>,
        db: Option<PathBuf>,
        seconds: u64,
        timeout: u64,
    },
}

pub const DEFAULT_SCAN_TIMEOUT_SECS: u64 = 12;
/// Connect-based commands reuse the upstream `oura` CLI scan-window default.
pub const DEFAULT_CONNECT_TIMEOUT_SECS: u64 = 25;
pub const DEFAULT_NAME_NEEDLE: &str = "Oura";
pub const DEFAULT_LIVE_SECONDS: u64 = 30;
pub const DEFAULT_HOURLY_DAYS: u32 = 7;

/// Usage text. Printed to **stderr** (stdout is reserved for JSON).
pub const USAGE: &str = "\
usage: oura-sailfish-helper <command> [options]

commands:
  version
  scan       [--timeout N] [--name NEEDLE]
  info       --address ID [--key-file PATH] [--timeout N]
  features   --address ID --key-file PATH [--changes JSON] [--timeout N]
  pair       --address ID --key-file PATH [--timeout N]
  sync       --address ID --key-file PATH --db PATH [--timeout N]
  summary    --db PATH [--tz-offset HOURS]
  hourly-hr  --db PATH [--tz-offset HOURS] [--days N]
  workout-hr (same options as live-hr, saves to workout history)
  live-hr    --address ID [--key-file PATH] [--db PATH] [--seconds N] [--timeout N]

--tz-offset is hours east of UTC (float, e.g. 2 or -5.5); --days 0 means all.
";

fn bad(message: impl std::fmt::Display) -> HelperError {
    HelperError::new(Code::BadArgs, message)
}

/// Collect `--flag value` / `--flag=value` pairs; reject unknown flags and
/// stray positional arguments. Last occurrence of a flag wins.
fn parse_flags(args: &[String], allowed: &[&str]) -> Result<Vec<(String, String)>, HelperError> {
    let mut out: Vec<(String, String)> = Vec::new();
    let mut i = 0;
    while i < args.len() {
        let tok = &args[i];
        let Some(rest) = tok.strip_prefix("--") else {
            return Err(bad(format!("unexpected argument '{tok}'")));
        };
        let (name, value, next): (&str, &str, usize) = match rest.split_once('=') {
            Some((n, v)) => (n, v, i + 1),
            None => {
                let v = args.get(i + 1).ok_or_else(|| {
                    bad(format!("option '--{rest}' requires a value"))
                })?;
                (rest, v.as_str(), i + 2)
            }
        };
        if !allowed.contains(&name) {
            return Err(bad(format!("unexpected option '--{name}'")));
        }
        out.push((name.to_string(), value.to_string()));
        i = next;
    }
    Ok(out)
}

fn get<'a>(flags: &'a [(String, String)], name: &str) -> Option<&'a str> {
    flags
        .iter()
        .rev()
        .find(|(k, _)| k == name)
        .map(|(_, v)| v.as_str())
}

fn require_str(flags: &[(String, String)], name: &str, cmd: &str) -> Result<String, HelperError> {
    let v = get(flags, name)
        .ok_or_else(|| bad(format!("{cmd} requires --{name}")))?
        .trim();
    if v.is_empty() {
        return Err(bad(format!("--{name} must not be empty")));
    }
    Ok(v.to_string())
}

fn opt_path(flags: &[(String, String)], name: &str) -> Result<Option<PathBuf>, HelperError> {
    match get(flags, name) {
        None => Ok(None),
        Some(v) => {
            if v.trim().is_empty() {
                Err(bad(format!("--{name} must not be empty")))
            } else {
                Ok(Some(PathBuf::from(v)))
            }
        }
    }
}

fn req_path(flags: &[(String, String)], name: &str, cmd: &str) -> Result<PathBuf, HelperError> {
    Ok(PathBuf::from(require_str(flags, name, cmd)?))
}

fn parse_num<T: std::str::FromStr>(
    flags: &[(String, String)],
    name: &str,
    default: T,
) -> Result<T, HelperError>
where
    T::Err: std::fmt::Display,
{
    match get(flags, name) {
        None => Ok(default),
        Some(v) => v
            .trim()
            .parse::<T>()
            .map_err(|e| bad(format!("--{name} '{v}' is not a valid number: {e}"))),
    }
}

/// Parse `argv` (without the program name) into a [`Command`].
pub fn parse(args: &[String]) -> Result<Command, HelperError> {
    let (cmd, rest) = args
        .split_first()
        .ok_or_else(|| bad("no command given"))?;
    match cmd.as_str() {
        "version" => {
            no_extras(rest)?;
            Ok(Command::Version)
        }
        "scan" => {
            let f = parse_flags(rest, &["timeout", "name"])?;
            Ok(Command::Scan {
                timeout: parse_num(&f, "timeout", DEFAULT_SCAN_TIMEOUT_SECS)?,
                name: get(&f, "name").unwrap_or(DEFAULT_NAME_NEEDLE).to_string(),
            })
        }
        "info" => {
            let f = parse_flags(rest, &["address", "key-file", "timeout"])?;
            Ok(Command::Info {
                address: require_str(&f, "address", "info")?,
                key_file: opt_path(&f, "key-file")?,
                timeout: parse_num(&f, "timeout", DEFAULT_CONNECT_TIMEOUT_SECS)?,
            })
        }
        "features" => {
            let f = parse_flags(rest, &["address", "key-file", "changes", "timeout"])?;
            let changes: std::collections::BTreeMap<u8, u8> =
                serde_json::from_str(get(&f, "changes").unwrap_or("{}"))
                    .map_err(|_| bad("expected a JSON object of feature IDs and modes"))?;
            for (&id, &mode) in &changes {
                if mode > 1 || !oura_protocol::protocol::CAPTURE_FEATURES.iter().any(|f| f.0 == id) {
                    return Err(bad("unsupported feature or mode"));
                }
            }
            Ok(Command::Features {
                address: require_str(&f, "address", "features")?,
                key_file: req_path(&f, "key-file", "features")?,
                changes: changes.into_iter().collect(),
                timeout: parse_num(&f, "timeout", DEFAULT_CONNECT_TIMEOUT_SECS)?,
            })
        }
        "pair" => {
            let f = parse_flags(rest, &["address", "key-file", "timeout"])?;
            Ok(Command::Pair {
                address: require_str(&f, "address", "pair")?,
                key_file: req_path(&f, "key-file", "pair")?,
                timeout: parse_num(&f, "timeout", DEFAULT_CONNECT_TIMEOUT_SECS)?,
            })
        }
        "sync" => {
            let f = parse_flags(rest, &["address", "key-file", "db", "timeout"])?;
            Ok(Command::Sync {
                address: require_str(&f, "address", "sync")?,
                key_file: req_path(&f, "key-file", "sync")?,
                db: req_path(&f, "db", "sync")?,
                timeout: parse_num(&f, "timeout", DEFAULT_CONNECT_TIMEOUT_SECS)?,
            })
        }
        "summary" => {
            let f = parse_flags(rest, &["db", "tz-offset"])?;
            Ok(Command::Summary {
                db: req_path(&f, "db", "summary")?,
                tz_offset: parse_num(&f, "tz-offset", 0.0)?,
            })
        }
        "hourly-hr" => {
            let f = parse_flags(rest, &["db", "tz-offset", "days"])?;
            Ok(Command::HourlyHr {
                db: req_path(&f, "db", "hourly-hr")?,
                tz_offset: parse_num(&f, "tz-offset", 0.0)?,
                // 0 is meaningful upstream: "all history".
                days: parse_num(&f, "days", DEFAULT_HOURLY_DAYS)?,
            })
        }
        "live-hr" | "workout-hr" => {
            let f = parse_flags(rest, &["address", "key-file", "db", "seconds", "timeout"])?;
            Ok(Command::LiveHr {
                workout: cmd == "workout-hr",
                address: require_str(&f, "address", "live-hr")?,
                key_file: opt_path(&f, "key-file")?,
                db: opt_path(&f, "db")?,
                seconds: parse_num(&f, "seconds", DEFAULT_LIVE_SECONDS)?,
                timeout: parse_num(&f, "timeout", DEFAULT_CONNECT_TIMEOUT_SECS)?,
            })
        }
        other => Err(bad(format!("unknown command '{other}'"))),
    }
}

fn no_extras(rest: &[String]) -> Result<(), HelperError> {
    if let Some(tok) = rest.first() {
        return Err(bad(format!("unexpected argument '{tok}'")));
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn args(list: &[&str]) -> Vec<String> {
        list.iter().map(|s| s.to_string()).collect()
    }

    fn parse_ok(list: &[&str]) -> Command {
        parse(&args(list)).expect("parse should succeed")
    }

    fn parse_err(list: &[&str]) -> HelperError {
        parse(&args(list)).expect_err("parse should fail")
    }

    #[test]
    fn no_args_is_bad_args() {
        let e = parse_err(&[]);
        assert_eq!(e.code, Code::BadArgs);
        assert!(e.message.contains("no command"));
    }

    #[test]
    fn unknown_command_is_bad_args() {
        let e = parse_err(&["frobnicate"]);
        assert_eq!(e.code, Code::BadArgs);
        assert!(e.message.contains("unknown command 'frobnicate'"));
    }

    #[test]
    fn version_takes_no_arguments() {
        assert_eq!(parse_ok(&["version"]), Command::Version);
        let e = parse_err(&["version", "extra"]);
        assert_eq!(e.code, Code::BadArgs);
    }

    #[test]
    fn scan_defaults() {
        assert_eq!(
            parse_ok(&["scan"]),
            Command::Scan {
                timeout: 12,
                name: "Oura".into(),
            }
        );
    }

    #[test]
    fn scan_explicit_flags_both_forms() {
        assert_eq!(
            parse_ok(&["scan", "--timeout", "5", "--name", "Ring 4"]),
            Command::Scan {
                timeout: 5,
                name: "Ring 4".into(),
            }
        );
        assert_eq!(
            parse_ok(&["scan", "--timeout=7", "--name=Oura Ring 5"]),
            Command::Scan {
                timeout: 7,
                name: "Oura Ring 5".into(),
            }
        );
    }

    #[test]
    fn info_requires_address_and_defaults() {
        let e = parse_err(&["info"]);
        assert_eq!(e.code, Code::BadArgs);
        assert!(e.message.contains("--address"));

        assert_eq!(
            parse_ok(&["info", "--address", "AA:BB:CC:DD:EE:FF"]),
            Command::Info {
                address: "AA:BB:CC:DD:EE:FF".into(),
                key_file: None,
                timeout: DEFAULT_CONNECT_TIMEOUT_SECS,
            }
        );
        assert_eq!(
            parse_ok(&[
                "info",
                "--address", "AA",
                "--key-file", "/tmp/oura.key",
                "--timeout", "9"
            ]),
            Command::Info {
                address: "AA".into(),
                key_file: Some(PathBuf::from("/tmp/oura.key")),
                timeout: 9,
            }
        );
    }

    #[test]
    fn pair_and_sync_require_their_arguments() {
        let e = parse_err(&["pair", "--address", "AA"]);
        assert!(e.message.contains("--key-file"));
        assert_eq!(parse_ok(&["pair", "--address", "AA", "--key-file", "/k"]),
            Command::Pair {
                address: "AA".into(),
                key_file: PathBuf::from("/k"),
                timeout: DEFAULT_CONNECT_TIMEOUT_SECS,
            });

        let e = parse_err(&["sync", "--address", "AA", "--key-file", "/k"]);
        assert!(e.message.contains("--db"));
        assert_eq!(
            parse_ok(&["sync", "--address", "AA", "--key-file", "/k", "--db", "/d.db"]),
            Command::Sync {
                address: "AA".into(),
                key_file: PathBuf::from("/k"),
                db: PathBuf::from("/d.db"),
                timeout: DEFAULT_CONNECT_TIMEOUT_SECS,
            }
        );
    }

    #[test]
    fn summary_and_hourly_hr_parsing() {
        assert_eq!(
            parse_ok(&["summary", "--db", "/d.db"]),
            Command::Summary {
                db: PathBuf::from("/d.db"),
                tz_offset: 0.0,
            }
        );
        assert_eq!(
            parse_ok(&["summary", "--db", "/d.db", "--tz-offset", "2.5"]),
            Command::Summary {
                db: PathBuf::from("/d.db"),
                tz_offset: 2.5,
            }
        );
        // Negative and fractional offsets parse.
        match parse_ok(&["hourly-hr", "--db", "/d.db", "--tz-offset", "-5.5", "--days", "0"]) {
            Command::HourlyHr { tz_offset, days, .. } => {
                assert_eq!(tz_offset, -5.5);
                assert_eq!(days, 0);
            }
            other => panic!("unexpected {other:?}"),
        }
        assert_eq!(
            parse_ok(&["hourly-hr", "--db", "/d.db", "--days", "0"]),
            Command::HourlyHr {
                db: PathBuf::from("/d.db"),
                tz_offset: 0.0,
                days: 0,
            }
        );
        // Default days is 7.
        match parse_ok(&["hourly-hr", "--db", "/d.db"]) {
            Command::HourlyHr { days, .. } => assert_eq!(days, 7),
            other => panic!("unexpected {other:?}"),
        }
    }

    #[test]
    fn live_hr_parsing() {
        assert_eq!(
            parse_ok(&["live-hr", "--address", "AA"]),
            Command::LiveHr {
                workout: false,
                address: "AA".into(),
                key_file: None,
                db: None,
                seconds: 30,
                timeout: DEFAULT_CONNECT_TIMEOUT_SECS,
            }
        );
        assert_eq!(
            parse_ok(&[
                "live-hr", "--address", "AA", "--key-file", "/k", "--db", "/d.db", "--seconds", "10"
            ]),
            Command::LiveHr {
                workout: false,
                address: "AA".into(),
                key_file: Some(PathBuf::from("/k")),
                db: Some(PathBuf::from("/d.db")),
                seconds: 10,
                timeout: DEFAULT_CONNECT_TIMEOUT_SECS,
            }
        );
    }

    #[test]
    fn malformed_numbers_and_flags_are_bad_args() {
        for bad_args in [
            vec!["scan", "--timeout", "abc"],
            vec!["scan", "--timeout", "-3"],
            vec!["summary", "--db", "/d.db", "--tz-offset", "x"],
            vec!["hourly-hr", "--db", "/d.db", "--days", "-1"],
            vec!["live-hr", "--address", "AA", "--seconds", "1.5"],
        ] {
            let e = parse_err(&bad_args);
            assert_eq!(e.code, Code::BadArgs, "for {bad_args:?}");
        }

        // Unknown option / stray positional / missing value / empty value.
        assert!(parse_err(&["info", "--address", "AA", "--bogus", "1"])
            .message
            .contains("unexpected option '--bogus'"));
        assert!(parse_err(&["scan", "extra"])
            .message
            .contains("unexpected argument 'extra'"));
        assert!(parse_err(&["scan", "--timeout"]).message.contains("requires a value"));
        assert!(parse_err(&["info", "--address", ""]).message.contains("must not be empty"));
        assert!(parse_err(&["info", "--address", "   "]).message.contains("must not be empty"));
    }

    #[test]
    fn last_flag_wins() {
        assert_eq!(
            parse_ok(&["scan", "--timeout", "5", "--timeout", "8"]),
            Command::Scan {
                timeout: 8,
                name: "Oura".into(),
            }
        );
    }
}

#[test]
fn capture_cli_is_read_only_by_default_and_rejects_unknown_modes() {
    let parse_change = |s: &str| parse(&["features", "--address", "test", "--key-file", "/k",
        "--changes", s].map(String::from));
    assert!(matches!(parse_change("{}"), Ok(Command::Features { changes, .. }) if changes.is_empty()));
    assert!(parse_change(r#"{"11":1,"3":1}"#).is_ok());
    for invalid in [r#"{"3":2}"#, r#"{"0":1}"#, r#"{"4":true}"#, "null"] {
        assert!(parse_change(invalid).is_err());
    }
}
