//! Error codes and the JSON envelope for the helper CLI.
//!
//! Contract (PLAN.md "Helper CLI contract"): every non-`live-hr` command prints
//! exactly one JSON object on stdout — `{"ok":true,"data":...}` (exit 0) or
//! `{"ok":false,"error":{"code":...,"message":...}}` (exit 1). Codes are the
//! stable strings below; `message` carries the actionable detail.

use std::fmt;

use serde_json::{json, Value};

use oura_link::Error as LinkError;
use oura_store::error::Error as StoreError;

/// Stable error codes from the CLI contract.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Code {
    BadArgs,
    BleError,
    AuthError,
    DeviceNotFound,
    Timeout,
    SummaryFailed,
    DbError,
    IoError,
    Unknown,
}

impl Code {
    pub fn as_str(&self) -> &'static str {
        match self {
            Code::BadArgs => "bad_args",
            Code::BleError => "ble_error",
            Code::AuthError => "auth_error",
            Code::DeviceNotFound => "device_not_found",
            Code::Timeout => "timeout",
            Code::SummaryFailed => "summary_failed",
            Code::DbError => "db_error",
            Code::IoError => "io_error",
            Code::Unknown => "unknown",
        }
    }
}

/// A classified command failure: a stable contract code plus a human-readable
/// message. Produced by the `From` impls for the vendored crates' error types
/// and by [`classify`] for internal (anyhow) errors.
#[derive(Debug)]
pub struct HelperError {
    pub code: Code,
    pub message: String,
}

impl HelperError {
    pub fn new(code: Code, message: impl fmt::Display) -> Self {
        Self {
            code,
            message: message.to_string(),
        }
    }

    /// The same error with `prefix` prepended to the message (`"prefix: msg"`).
    pub fn prefixed(self, prefix: &str) -> Self {
        HelperError {
            code: self.code,
            message: format!("{prefix}: {}", self.message),
        }
    }
}

impl fmt::Display for HelperError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        // Message only; the code travels in the envelope, not in prose.
        f.write_str(&self.message)
    }
}

// Implement std::error::Error so HelperError can flow through anyhow contexts
// (`.context(...)` on a `?`-converted HelperError) and still be recovered by
// [`classify`] with its original code.
impl std::error::Error for HelperError {}

/// Map an `oura-link` error onto a contract code.
pub fn link_code(e: &LinkError) -> Code {
    match e {
        LinkError::DeviceNotFound => Code::DeviceNotFound,
        LinkError::ConnectTimeout => Code::Timeout,
        LinkError::Auth(_) => Code::AuthError,
        // Ble / CharacteristicNotFound / Protocol / Io are all link-transport
        // conditions; the message carries the detail.
        LinkError::Ble(_) | LinkError::CharacteristicNotFound(_) | LinkError::Protocol(_) | LinkError::Io(_) => {
            Code::BleError
        }
    }
}

impl From<LinkError> for HelperError {
    fn from(e: LinkError) -> Self {
        let code = link_code(&e);
        let rendered = e.to_string();
        // Some BlueZ D-Bus failures on Sailfish OS (e.g. setting Powered from
        // an unprivileged/sandboxed process) arrive with an empty error body.
        // Turn that into an actionable message instead of "ble error: ".
        let message = match &e {
            LinkError::Ble(detail) if detail.trim().is_empty() => {
                "Bluetooth is off or unavailable (enable Bluetooth and try again)".to_string()
            }
            _ if rendered.trim_end().ends_with("ble error:") => {
                "Bluetooth is off or unavailable (enable Bluetooth and try again)".to_string()
            }
            _ => rendered,
        };
        HelperError::new(code, message)
    }
}

impl From<StoreError> for HelperError {
    fn from(e: StoreError) -> Self {
        HelperError::new(Code::DbError, e)
    }
}

impl From<std::io::Error> for HelperError {
    fn from(e: std::io::Error) -> Self {
        HelperError::new(Code::IoError, e)
    }
}

/// Join an anyhow error chain into one `"context: cause: ..."` message so the
/// envelope carries the actionable detail instead of only the outermost context.
pub fn chain_message(err: &anyhow::Error) -> String {
    let mut parts: Vec<String> = err.chain().map(|c| c.to_string()).collect();
    parts.dedup();
    parts.join(": ")
}

/// Classify an internal (anyhow) error into a contract code by inspecting the
/// whole chain for known error types; `default` applies when nothing
/// recognizable is found (e.g. a plain `anyhow!` from the summary code).
pub fn classify(err: anyhow::Error, default: Code) -> HelperError {
    let message = chain_message(&err);
    for cause in err.chain() {
        if let Some(he) = cause.downcast_ref::<HelperError>() {
            return HelperError {
                code: he.code,
                message,
            };
        }
        if let Some(link) = cause.downcast_ref::<LinkError>() {
            return HelperError {
                code: link_code(link),
                message,
            };
        }
        if cause.downcast_ref::<StoreError>().is_some() {
            return HelperError {
                code: Code::DbError,
                message,
            };
        }
        if cause.downcast_ref::<std::io::Error>().is_some() {
            return HelperError {
                code: Code::IoError,
                message,
            };
        }
    }
    HelperError {
        code: default,
        message,
    }
}

/// The success envelope: `{"ok":true,"data":...}`.
pub fn ok_envelope(data: Value) -> Value {
    json!({ "ok": true, "data": data })
}

/// The failure envelope: `{"ok":false,"error":{"code":...,"message":...}}`.
pub fn err_envelope(err: &HelperError) -> Value {
    json!({
        "ok": false,
        "error": { "code": err.code.as_str(), "message": err.message },
    })
}

/// Print the success envelope to stdout (the only stdout write in envelope mode).
pub fn print_ok(data: Value) {
    print_line(&ok_envelope(data));
}

/// Print the failure envelope to stdout.
pub fn print_err(err: &HelperError) {
    print_line(&err_envelope(err));
}

/// Write one line of JSON to stdout and flush. stdout is a `LineWriter`, so the
/// explicit flush keeps pipe consumers (the Sailfish controller) from waiting on
/// a 8 KB buffer boundary.
fn print_line(value: &Value) {
    use std::io::Write;
    let mut out = std::io::stdout().lock();
    let _ = writeln!(out, "{value}");
    let _ = out.flush();
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn codes_match_the_contract_strings() {
        assert_eq!(Code::BadArgs.as_str(), "bad_args");
        assert_eq!(Code::BleError.as_str(), "ble_error");
        assert_eq!(Code::AuthError.as_str(), "auth_error");
        assert_eq!(Code::DeviceNotFound.as_str(), "device_not_found");
        assert_eq!(Code::Timeout.as_str(), "timeout");
        assert_eq!(Code::SummaryFailed.as_str(), "summary_failed");
        assert_eq!(Code::DbError.as_str(), "db_error");
        assert_eq!(Code::IoError.as_str(), "io_error");
        assert_eq!(Code::Unknown.as_str(), "unknown");
    }

    #[test]
    fn envelope_shapes() {
        let ok = ok_envelope(json!({ "n": 1 }));
        assert_eq!(ok, json!({ "ok": true, "data": { "n": 1 } }));

        let err = HelperError::new(Code::BleError, "boom");
        let e = err_envelope(&err);
        assert_eq!(
            e,
            json!({ "ok": false, "error": { "code": "ble_error", "message": "boom" } })
        );
        // Exactly one line of JSON, no trailing prose.
        assert!(!e.to_string().contains('\n'));
    }

    #[test]
    fn link_errors_map_to_codes() {
        assert_eq!(
            HelperError::from(LinkError::DeviceNotFound).code,
            Code::DeviceNotFound
        );
        assert_eq!(
            HelperError::from(LinkError::ConnectTimeout).code,
            Code::Timeout
        );
        assert_eq!(
            HelperError::from(LinkError::Auth("bad key".into())).code,
            Code::AuthError
        );
        assert_eq!(
            HelperError::from(LinkError::Ble("x".into())).code,
            Code::BleError
        );
        assert_eq!(
            HelperError::from(LinkError::CharacteristicNotFound("c".into())).code,
            Code::BleError
        );
        assert_eq!(
            HelperError::from(LinkError::Protocol("p".into())).code,
            Code::BleError
        );
    }

    #[test]
    fn classify_walks_the_anyhow_chain() {
        // Context around a link error keeps the mapped code, message gains detail.
        let e = anyhow::Error::from(LinkError::DeviceNotFound).context("connecting to ring");
        let h = classify(e, Code::BleError);
        assert_eq!(h.code, Code::DeviceNotFound);
        assert_eq!(h.message, "connecting to ring: no matching Oura ring found");

        // A plain anyhow error falls back to the caller's default code.
        let e = anyhow::anyhow!("no decoded events in /x — run `oura sync` first");
        let h = classify(e, Code::SummaryFailed);
        assert_eq!(h.code, Code::SummaryFailed);
        assert!(h.message.contains("no decoded events"));

        // A HelperError already in the chain keeps its original code.
        let e = anyhow::Error::from(HelperError::new(Code::BadArgs, "bad --days"))
            .context("while parsing");
        let h = classify(e, Code::Unknown);
        assert_eq!(h.code, Code::BadArgs);
        assert_eq!(h.message, "while parsing: bad --days");

        // Store errors classify as db_error.
        let e = anyhow::Error::from(oura_store::error::Error::Storage("disk full".into()));
        let h = classify(e, Code::Unknown);
        assert_eq!(h.code, Code::DbError);

        // io errors classify as io_error.
        let e = anyhow::Error::from(std::io::Error::new(
            std::io::ErrorKind::NotFound,
            "no such file",
        ));
        let h = classify(e, Code::Unknown);
        assert_eq!(h.code, Code::IoError);
    }
}
