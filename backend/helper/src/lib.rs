//! `oura-sailfish-helper` — the JSON CLI bridging the Sailfish OS Oura app to
//! an Oura ring via the vendored open_oura / open_health crates.
//!
//! Contract (PLAN.md "Helper CLI contract"): stdout carries exactly one JSON
//! envelope per command — `{"ok":true,"data":...}` (exit 0) or
//! `{"ok":false,"error":{"code":...,"message":...}}` (exit 1) — except
//! `live-hr`, which streams newline-delimited JSON. All diagnostics go to
//! stderr (tracing), never to stdout.

mod cardio;
mod steps;
mod cli;
mod cmds;
mod error;
mod keys;

use serde_json::json;

use crate::cli::Command;

#[tokio::main]
pub async fn cli_main(skip: usize) -> i32 {
    // Diagnostics to stderr only; stdout is reserved for JSON/NDJSON.
    tracing_subscriber::fmt()
        .with_env_filter(
            tracing_subscriber::EnvFilter::try_from_default_env()
                // btleplug logs a benign dispatch error after we disconnect.
                .unwrap_or_else(|_| "warn,oura=info,btleplug=off".into()),
        )
        .with_writer(std::io::stderr)
        .with_target(false)
        .init();

    let args: Vec<String> = std::env::args().skip(skip).collect();
    let code = run(args).await;
    // Flush stdout before exiting so pipe consumers never lose the last line.
    use std::io::Write;
    let _ = std::io::stdout().flush();
    code
}

async fn run(args: Vec<String>) -> i32 {
    if args.is_empty() || matches!(args[0].as_str(), "help" | "--help" | "-h") {
        // Usage is not JSON: stderr only.
        eprint!("{}", cli::USAGE);
        return 0;
    }

    let cmd = match cli::parse(&args) {
        Ok(c) => c,
        Err(e) => {
            error::print_err(&e);
            return 1;
        }
    };

    if let Command::LiveHr {
        workout,
        address,
        key_file,
        db,
        seconds,
        timeout,
    } = cmd
    {
        // live-hr streams NDJSON: runtime failures become a
        // {"type":"error",...} line and exit 1 — never an envelope printed on
        // top of a possibly partial stream.
        match cmds::live_hr(&address, &key_file, &db, seconds, timeout, workout).await {
            Ok(()) => 0,
            Err(e) => {
                let _ = cmds::ndjson_line(&json!({
                    "type": "error",
                    "code": e.code.as_str(),
                    "message": e.message,
                }));
                1
            }
        }
    } else {
        match cmds::run(cmd).await {
            Ok(data) => {
                error::print_ok(data);
                0
            }
            Err(e) => {
                error::print_err(&e);
                1
            }
        }
    }
}

// Called before Qt initialization, in the private --oura-helper child process.
#[no_mangle]
pub extern "C" fn oura_helper_main() -> i32 {
    cli_main(2)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[tokio::test]
    async fn run_version_prints_ok_envelope() {
        // Exercises the dispatch path without touching stdout: cmds::run is
        // the same call main makes before printing.
        let cmd = cli::parse(&["version".to_string()]).unwrap();
        let data = cmds::run(cmd).await.expect("version must succeed");
        assert_eq!(
            error::ok_envelope(data),
            json!({
                "ok": true,
                "data": { "name": "oura-sailfish-helper", "version": "0.1.0" }
            })
        );
    }

    #[tokio::test]
    async fn run_unknown_command_is_bad_args_envelope() {
        let e = cli::parse(&["nope".to_string()]).expect_err("must fail");
        assert_eq!(e.code, error::Code::BadArgs);
        let env = error::err_envelope(&e);
        assert_eq!(env["ok"], json!(false));
        assert_eq!(env["error"]["code"], json!("bad_args"));
    }
}
