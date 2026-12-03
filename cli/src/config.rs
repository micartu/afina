//! Persistent settings: `~/.config/afina/cli.saved` (`$XDG_CONFIG_HOME/afina/cli.saved`).
//!
//! The file holds the Keycloak + API connection settings so the user configures them
//! once, plus the current access/refresh tokens so re-runs do not need a password.
//! It contains secrets, so it is written with `0600` permissions.

use std::fs;
use std::io::{ErrorKind, Write};
use std::path::PathBuf;
use std::time::{SystemTime, UNIX_EPOCH};

use serde::{Deserialize, Serialize};

pub const CONFIG_ENV: &str = "AFINA_CLI_CONFIG";
pub const API_URL_ENV: &str = "AFINA_CLI_API_URL";
pub const AUTH_URL_ENV: &str = "AFINA_CLI_AUTH_URL";

const DEFAULT_API_URL: &str = "http://localhost:5455";
const DEFAULT_AUTH_URL: &str = "http://localhost:8080";
const DEFAULT_REALM: &str = "afinapp";
const DEFAULT_CLIENT_ID: &str = "webfrontend";
const DEFAULT_CLIENT_SECRET: &str = "O94wFQrYPY4Eg2AZvMUQFR71203FwC1r";

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default)]
pub struct Settings {
    /// Base URL of the AfinApp API service, e.g. `http://localhost:5455`.
    pub api_url: String,
    /// Keycloak base URL, e.g. `http://localhost:8080`.
    pub auth_url: String,
    pub realm: String,
    pub client_id: String,
    /// Public client secret used by the password grant (same client as the web frontend).
    pub client_secret: String,
    /// Client id used when redeeming a refresh token (defaults to `client_id`).
    pub refresh_client_id: String,
    /// Last username that logged in, pre-fills the login prompt.
    pub username: String,

    /// Cached access token (JWT).
    pub access_token: Option<String>,
    /// Keycloak refresh token, used to mint a new access token when it expires.
    pub refresh_token: Option<String>,
    /// Expiry of `access_token` as a unix timestamp in seconds.
    pub access_token_expires_at: Option<i64>,
    /// Expiry of `refresh_token` as a unix timestamp in seconds (0 / None = unknown).
    pub refresh_token_expires_at: Option<i64>,
    /// Last time the user successfully authenticated (unix seconds).
    pub last_login_at: Option<i64>,
}

impl Default for Settings {
    fn default() -> Self {
        Self {
            api_url: DEFAULT_API_URL.to_string(),
            auth_url: DEFAULT_AUTH_URL.to_string(),
            realm: DEFAULT_REALM.to_string(),
            client_id: DEFAULT_CLIENT_ID.to_string(),
            client_secret: DEFAULT_CLIENT_SECRET.to_string(),
            refresh_client_id: DEFAULT_CLIENT_ID.to_string(),
            username: String::new(),
            access_token: None,
            refresh_token: None,
            access_token_expires_at: None,
            refresh_token_expires_at: None,
            last_login_at: None,
        }
    }
}

impl Settings {
    pub fn token_endpoint(&self) -> String {
        format!(
            "{}/realms/{}/protocol/openid-connect/token",
            self.auth_url.trim_end_matches('/'),
            self.realm
        )
    }

    pub fn refresh_client_id(&self) -> &str {
        if self.refresh_client_id.is_empty() {
            &self.client_id
        } else {
            &self.refresh_client_id
        }
    }

    /// Fallback OIDC client used to redeem refresh tokens. The API service client is a
    /// confidential client that also accepts the password grant for its own audience.
    pub fn api_client_id(&self) -> &str {
        "apiservice"
    }

    /// Path of the settings file. `AFINA_CLI_CONFIG` overrides the location.
    pub fn path() -> PathBuf {
        if let Ok(p) = std::env::var(CONFIG_ENV) {
            if !p.trim().is_empty() {
                return PathBuf::from(p);
            }
        }
        config_dir().join("cli.saved")
    }

    /// Loads settings, applying environment overrides and defaults for whatever is
    /// missing. Never fails hard: an unreadable file yields defaults plus a warning.
    pub fn load() -> (Self, Option<String>) {
        let path = Self::path();
        let mut warning = None;
        let mut value = Settings::default();

        match fs::read_to_string(&path) {
            Ok(text) => match serde_json::from_str::<Settings>(&blank_non_strings(&text)) {
                Ok(loaded) => value = loaded,
                Err(e) => warning = Some(format!("settings {} are not valid: {e}", path.display())),
            },
            Err(e) if e.kind() == ErrorKind::NotFound => {}
            Err(e) => warning = Some(format!("cannot read {}: {e}", path.display())),
        }

        value.apply_env();
        value.fill_defaults();
        (value, warning)
    }

    fn apply_env(&mut self) {
        if let Ok(v) = std::env::var(API_URL_ENV) {
            if !v.trim().is_empty() {
                self.api_url = v;
            }
        }
        if let Ok(v) = std::env::var(AUTH_URL_ENV) {
            if !v.trim().is_empty() {
                self.auth_url = v;
            }
        }
    }

    fn fill_defaults(&mut self) {
        let d = Settings::default();
        for (field, default) in [
            (&mut self.api_url, d.api_url),
            (&mut self.auth_url, d.auth_url),
            (&mut self.realm, d.realm),
            (&mut self.client_id, d.client_id),
            (&mut self.client_secret, d.client_secret),
        ] {
            if field.trim().is_empty() {
                *field = default;
            }
        }
        if self.refresh_client_id.trim().is_empty() {
            self.refresh_client_id = self.client_id.clone();
        }
    }

    pub fn save(&self) -> Result<(), String> {
        let path = Self::path();
        if let Some(parent) = path.parent() {
            if !parent.as_os_str().is_empty() {
                fs::create_dir_all(parent)
                    .map_err(|e| format!("cannot create {}: {e}", parent.display()))?;
            }
        }

        let text = serde_json::to_string_pretty(self)
            .map_err(|e| format!("cannot serialize settings: {e}"))?;

        // Write to a sibling temp file first and then rename so a crash never leaves a
        // truncated (and therefore unusable) settings file behind.
        let tmp = path.with_extension("saved.tmp");
        {
            let mut file = fs::OpenOptions::new()
                .create(true)
                .truncate(true)
                .write(true)
                .open(&tmp)
                .map_err(|e| format!("cannot write {}: {e}", tmp.display()))?;
            restrict_permissions(&tmp)?;
            file.write_all(text.as_bytes())
                .and_then(|_| file.write_all(b"\n"))
                .map_err(|e| format!("cannot write {}: {e}", tmp.display()))?;
            file.sync_all().ok();
        }
        fs::rename(&tmp, &path).map_err(|e| format!("cannot save {}: {e}", path.display()))?;
        restrict_permissions(&path)?;
        Ok(())
    }

    /// True when the cached access token is present and not about to expire.
    pub fn access_token_fresh(&self) -> bool {
        match (&self.access_token, self.access_token_expires_at) {
            (Some(t), Some(exp)) if !t.is_empty() => now_unix() + SKEW_SECS < exp,
            (Some(t), None) => !t.is_empty(),
            _ => false,
        }
    }

    /// An access token is stored but it is not (or no longer) usable.
    pub fn has_stale_access_token(&self) -> bool {
        self.access_token
            .as_deref()
            .map(|t| !t.is_empty())
            .unwrap_or(false)
            && !self.access_token_fresh()
    }

    pub fn has_refresh_token(&self) -> bool {
        self.refresh_token
            .as_deref()
            .map(|t| !t.is_empty())
            .unwrap_or(false)
    }

    pub fn clear_tokens(&mut self) {
        self.access_token = None;
        self.refresh_token = None;
        self.access_token_expires_at = None;
        self.refresh_token_expires_at = None;
    }

    /// Human-readable description of where this configuration points at.
    pub fn summary(&self) -> String {
        format!(
            "api={} auth={} realm={} client={}",
            self.api_url, self.auth_url, self.realm, self.client_id
        )
    }
}

/// Refresh a bit before the actual expiry so a request never races the clock.
const SKEW_SECS: i64 = 30;

pub fn now_unix() -> i64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs() as i64)
        .unwrap_or(0)
}

/// `~/.config/afina` (`$XDG_CONFIG_HOME/afina`). Shared with the SQLite store, which
/// keeps `afina.db` next to `cli.saved`.
pub fn config_dir() -> PathBuf {
    if let Ok(xdg) = std::env::var("XDG_CONFIG_HOME") {
        if !xdg.trim().is_empty() {
            return PathBuf::from(xdg).join("afina");
        }
    }
    match std::env::var("HOME") {
        Ok(home) if !home.trim().is_empty() => PathBuf::from(home).join(".config").join("afina"),
        _ => PathBuf::from(".config").join("afina"),
    }
}

/// Tolerate `null` written into fields that are plain strings (hand-edited files).
fn blank_non_strings(text: &str) -> String {
    // Cheap guard: only rewrite when the value would deserialize into a non-string.
    let mut value: serde_json::Value = match serde_json::from_str(text) {
        Ok(v) => v,
        Err(_) => return text.to_string(),
    };
    if let Some(map) = value.as_object_mut() {
        for key in [
            "api_url",
            "auth_url",
            "realm",
            "client_id",
            "client_secret",
            "refresh_client_id",
            "username",
        ] {
            if matches!(map.get(key), Some(serde_json::Value::Null)) {
                map.insert(key.to_string(), serde_json::Value::String(String::new()));
            }
        }
    }
    serde_json::to_string(&value).unwrap_or_else(|_| text.to_string())
}

fn restrict_permissions(path: &std::path::Path) -> Result<(), String> {
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        fs::set_permissions(path, fs::Permissions::from_mode(0o600))
            .map_err(|e| format!("cannot secure {}: {e}", path.display()))?;
    }
    #[cfg(not(unix))]
    let _ = path;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn defaults_have_endpoint() {
        let s = Settings::default();
        assert_eq!(
            s.token_endpoint(),
            "http://localhost:8080/realms/afinapp/protocol/openid-connect/token"
        );
        assert_eq!(s.refresh_client_id(), "webfrontend");
    }

    #[test]
    fn partial_files_are_filled() {
        let text = blank_non_strings(r#"{"username":"bob","api_url":null}"#);
        let s: Settings = serde_json::from_str(&text).unwrap();
        assert_eq!(s.username, "bob");
        assert_eq!(s.api_url, "");
        let mut s = s;
        s.fill_defaults();
        assert_eq!(s.api_url, DEFAULT_API_URL);
    }

    #[test]
    fn freshness_accounts_for_skew() {
        let mut s = Settings::default();
        assert!(!s.access_token_fresh());
        s.access_token = Some("t".into());
        s.access_token_expires_at = Some(now_unix() + 3600);
        assert!(s.access_token_fresh());
        s.access_token_expires_at = Some(now_unix() + 5);
        assert!(!s.access_token_fresh());
    }
}
