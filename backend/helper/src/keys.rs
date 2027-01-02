//! Auth-key loading, generation and persistence.
//!
//! Mirrors the upstream `oura` CLI semantics: a missing key file is "no key"
//! (not an error) — `pair` writes it, other commands skip auth. A key is 16
//! random bytes stored as 32 hex chars, owner-only (0600), persisted **before**
//! installation so a crash mid-pair never loses the only copy.

use std::path::Path;

use crate::error::{Code, HelperError};

/// Load a 16-byte key from `path`.
///
/// `None` (no path given) or a missing file yields `Ok(None)` — callers treat
/// that as "no key supplied". Present-but-invalid content is an error:
/// `io_error` when the file cannot be read, `bad_args` when it does not hold
/// exactly 32 hex chars.
pub fn load_key(path: &Option<std::path::PathBuf>) -> Result<Option<[u8; 16]>, HelperError> {
    let Some(path) = path else { return Ok(None) };
    // A missing file is not an error: `pair` writes it, others treat it as "no key".
    if !path.exists() {
        return Ok(None);
    }
    let text = std::fs::read_to_string(path).map_err(|e| {
        HelperError::new(
            Code::IoError,
            format!("reading key file {}: {e}", path.display()),
        )
    })?;
    parse_key_text(&text, &path.display().to_string()).map(Some)
}

/// Validate key text: trim whitespace, decode hex, require exactly 16 bytes.
pub fn parse_key_text(text: &str, what: &str) -> Result<[u8; 16], HelperError> {
    let bytes = hex::decode(text.trim()).map_err(|_| {
        HelperError::new(
            Code::BadArgs,
            format!("{what} is not valid hex (expected 32 hex chars)"),
        )
    })?;
    let len = bytes.len();
    let key: [u8; 16] = bytes.try_into().map_err(|_| {
        HelperError::new(
            Code::BadArgs,
            format!("{what} is not 16 bytes (expected 32 hex chars, got {len})"),
        )
    })?;
    Ok(key)
}

/// Generate a random 16-byte auth key from the OS CSPRNG.
pub fn generate_key() -> Result<[u8; 16], HelperError> {
    let mut key = [0u8; 16];
    getrandom::fill(&mut key)
        .map_err(|e| HelperError::new(Code::Unknown, format!("generating random auth key: {e}")))?;
    Ok(key)
}

/// Persist a key as hex with owner-only permissions (created 0600 from the
/// start so the key is never briefly world-readable; an already-existing file
/// is tightened too).
pub fn save_key(path: &Path, key: &[u8; 16]) -> Result<(), HelperError> {
    let contents = format!("{}\n", hex::encode(key));
    let fail = |e: std::io::Error| {
        HelperError::new(
            Code::IoError,
            format!("writing key file {}: {e}", path.display()),
        )
    };
    #[cfg(unix)]
    {
        use std::io::Write;
        use std::os::unix::fs::{OpenOptionsExt, PermissionsExt};
        let mut f = std::fs::OpenOptions::new()
            .write(true)
            .create(true)
            .truncate(true)
            .mode(0o600)
            .open(path)
            .map_err(fail)?;
        // mode() above only applies on create; tighten an already-existing file too.
        f.set_permissions(std::fs::Permissions::from_mode(0o600)).map_err(|e| {
            HelperError::new(
                Code::IoError,
                format!("setting key file permissions {}: {e}", path.display()),
            )
        })?;
        f.write_all(contents.as_bytes()).map_err(fail)?;
        f.sync_all().map_err(fail)?;
    }
    #[cfg(not(unix))]
    {
        std::fs::write(path, contents).map_err(fail)?;
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::atomic::{AtomicUsize, Ordering};

    static COUNTER: AtomicUsize = AtomicUsize::new(0);

    /// Unique per-test temp directory (no tempfile dependency needed).
    fn temp_dir(tag: &str) -> std::path::PathBuf {
        let n = COUNTER.fetch_add(1, Ordering::Relaxed);
        let mut p = std::env::temp_dir();
        p.push(format!(
            "oura_helper_keys_test_{}_{}_{}",
            std::process::id(),
            tag,
            n
        ));
        let _ = std::fs::remove_dir_all(&p);
        std::fs::create_dir_all(&p).expect("create temp dir");
        p
    }

    #[test]
    fn parse_key_text_accepts_32_hex_chars() {
        let hex32 = "4431967d8bacc2659743142b68391d9a";
        let key = parse_key_text(hex32, "test").expect("valid hex");
        assert_eq!(hex::encode(key), hex32);
        // Case-insensitive + surrounding whitespace/newlines are trimmed.
        let key2 = parse_key_text("  4431967D8BACC2659743142B68391D9A\n", "test").expect("valid");
        assert_eq!(key, key2);
    }

    #[test]
    fn parse_key_text_rejects_wrong_lengths_and_garbage() {
        let a31 = "a".repeat(31);
        let a33 = "a".repeat(33);
        let a64 = "a".repeat(64);
        for bad in [
            "",
            "abc",
            "0x4431967d8bacc2659743142b68391d9a",
            a31.as_str(),
            a33.as_str(),
            a64.as_str(),
        ] {
            let e = parse_key_text(bad, "test").expect_err("should reject");
            assert_eq!(e.code, Code::BadArgs);
            assert!(e.message.contains("32 hex chars"), "{}", e.message);
        }
    }

    #[test]
    fn load_key_missing_is_no_key() {
        // No path at all.
        assert_eq!(load_key(&None).expect("no path"), None);
        // Path given but file absent: still "no key", not an error.
        let dir = temp_dir("missing");
        let missing = dir.join("oura.key");
        assert_eq!(
            load_key(&Some(missing)).expect("missing file is ok"),
            None
        );
        std::fs::remove_dir_all(&dir).ok();
    }

    #[test]
    fn load_key_roundtrip_and_invalid_content() {
        let dir = temp_dir("roundtrip");
        let path = dir.join("oura.key");
        let key = [0xabu8; 16];
        save_key(&path, &key).expect("save");
        assert_eq!(load_key(&Some(path.clone())).expect("load"), Some(key));

        std::fs::write(&path, "not-hex!!").unwrap();
        let e = load_key(&Some(path.clone())).expect_err("invalid hex");
        assert_eq!(e.code, Code::BadArgs);
        assert!(e.message.contains("oura.key"), "{}", e.message);

        std::fs::remove_dir_all(&dir).ok();
    }

    #[test]
    fn generate_key_uses_os_csprng() {
        let k1 = generate_key().expect("csprng");
        let k2 = generate_key().expect("csprng");
        assert_ne!(k1, [0u8; 16]);
        assert_ne!(k1, k2);
    }

    #[cfg(unix)]
    #[test]
    fn save_key_writes_hex_with_mode_0600() {
        use std::os::unix::fs::PermissionsExt;

        let dir = temp_dir("save");
        let path = dir.join("oura.key");
        let key = [0x42u8; 16];

        // Pre-create world-readable to prove the mode is tightened, not just
        // applied on create.
        std::fs::write(&path, "stale").unwrap();
        std::fs::set_permissions(&path, std::fs::Permissions::from_mode(0o644)).unwrap();

        save_key(&path, &key).expect("save");
        let text = std::fs::read_to_string(&path).unwrap();
        assert_eq!(text.trim(), hex::encode(key));
        let mode = std::fs::metadata(&path).unwrap().permissions().mode() & 0o777;
        assert_eq!(mode, 0o600);

        std::fs::remove_dir_all(&dir).ok();
    }
}
