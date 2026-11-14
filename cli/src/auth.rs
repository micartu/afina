//! Keycloak authentication: the Resource Owner Password Credentials grant
//! (what `scripts/kc-login.sh` does), plus the `refresh_token` grant used when
//! the cached access token is expired.

use std::io::{BufRead, IsTerminal, Write};
use std::time::Duration;

use serde::Deserialize;
use ureq::Agent;

use crate::config::{now_unix, Settings};

const TIMEOUT: Duration = Duration::from_secs(30);

#[derive(Debug, Clone, Deserialize)]
pub struct TokenResponse {
    pub access_token: String,
    #[serde(default)]
    pub refresh_token: Option<String>,
    #[serde(default)]
    pub expires_in: Option<i64>,
    #[serde(default)]
    pub refresh_expires_in: Option<i64>,
    #[serde(default)]
    pub token_type: Option<String>,
}

impl TokenResponse {
    fn access_expiry(&self) -> Option<i64> {
        self.expires_in.filter(|s| *s > 0).map(|s| now_unix() + s)
    }

    fn refresh_expiry(&self) -> Option<i64> {
        self.refresh_expires_in
            .filter(|s| *s > 0)
            .map(|s| now_unix() + s)
    }
}

#[derive(Deserialize)]
struct KcError {
    #[serde(default)]
    error: Option<String>,
    #[serde(default)]
    error_description: Option<String>,
}

pub fn agent() -> Agent {
    ureq::AgentBuilder::new()
        .timeout_connect(Duration::from_secs(10))
        .timeout(TIMEOUT)
        .user_agent(concat!("afina-cli/", env!("CARGO_PKG_VERSION")))
        .build()
}

/// `true` when a 400/401 from the token endpoint means "the refresh token is dead"
/// (as opposed to a network hiccup where retrying later still makes sense).
fn refresh_token_rejected(detail: &str) -> bool {
    // `detail` is the message assembled by `post_token_form`, so it may be the raw
    // Keycloak JSON or just its `error_description`. Match the description text as well
    // as the raw `error` code.
    //
    // `invalid_client` / `unauthorized_client` mean the *client* (not the token) was
    // refused, so another client id is still worth trying — only grant errors end the
    // attempt.
    let parsed: Option<KcError> = serde_json::from_str(detail).ok();
    let code = parsed
        .as_ref()
        .and_then(|e| e.error.as_deref())
        .unwrap_or("")
        .to_ascii_lowercase();
    matches!(code.as_str(), "invalid_grant" | "invalid_token")
        || detail.contains("invalid_grant")
        || detail.contains("invalid_token")
        || detail.contains("Token is not active")
        || detail.contains("Session not active")
        || detail.contains("Invalid refresh token")
        || detail.contains("Refresh token expired")
        || detail.contains("Token is not active")
}

#[derive(Debug, PartialEq, Eq)]
pub enum RefreshOutcome {
    /// A new access token is now stored in the settings.
    Refreshed,
    /// Keycloak rejected the refresh token — a fresh password login is required.
    Rejected(String),
}

fn post_token_form(
    http: &Agent,
    settings: &Settings,
    form: &[(&str, &str)],
) -> Result<TokenResponse, String> {
    let encoded = form
        .iter()
        .map(|(k, v)| format!("{}={}", percent_encode(k), percent_encode(v)))
        .collect::<Vec<_>>()
        .join("&");

    let resp = http
        .post(&settings.token_endpoint())
        .set("Content-Type", "application/x-www-form-urlencoded")
        .set("Accept", "application/json")
        .send_bytes(encoded.as_bytes());

    let resp = match resp {
        Ok(r) => r,
        // ureq reports non-2xx as a transport-ish error carrying the response.
        Err(ureq::Error::Status(code, r)) => {
            let body = r.into_string().unwrap_or_default();
            let parsed: Option<KcError> = serde_json::from_str(&body).ok();
            let detail = parsed
                .as_ref()
                .and_then(|e| e.error_description.clone().or_else(|| e.error.clone()))
                .unwrap_or_else(|| body.trim().chars().take(300).collect());
            return Err(format!(
                "Keycloak rejected the request (HTTP {code}): {}",
                if detail.is_empty() {
                    "no details".to_string()
                } else {
                    detail
                }
            ));
        }
        Err(e) => {
            return Err(format!(
                "cannot reach Keycloak at {}: {e}",
                settings.token_endpoint()
            ))
        }
    };

    resp.into_json::<TokenResponse>()
        .map_err(|e| format!("unexpected token response: {e}"))
}

/// Password grant — the Rust equivalent of `scripts/kc-login.sh`.
pub fn login_with_password(
    http: &Agent,
    settings: &mut Settings,
    username: &str,
    password: &str,
) -> Result<(), String> {
    let token = post_token_form(
        http,
        settings,
        &[
            ("grant_type", "password"),
            ("client_id", settings.client_id.as_str()),
            ("client_secret", settings.client_secret.as_str()),
            ("username", username),
            ("password", password),
            ("scope", "openid email profile"),
        ],
    )?;

    apply_token(settings, token);
    settings.username = username.to_string();
    Ok(())
}

fn apply_token(settings: &mut Settings, token: TokenResponse) {
    settings.access_token_expires_at = token.access_expiry();
    settings.refresh_token_expires_at = token.refresh_expiry();
    settings.access_token = Some(token.access_token);
    if token
        .refresh_token
        .as_deref()
        .map(|t| !t.is_empty())
        .unwrap_or(false)
    {
        settings.refresh_token = token.refresh_token;
    }
    settings.last_login_at = Some(now_unix());
    let _ = token.token_type; // always "Bearer"
}

/// Attempts to trade the stored refresh token for a new access token.
///
/// Mirrors the frontend: Keycloak issues the refresh token to `webfrontend`, so it is
/// redeemed with the same client unless `refresh_client_id` says otherwise. If the
/// original client refuses (public client), the API service client is tried as well.
pub fn refresh(http: &Agent, settings: &mut Settings) -> Result<RefreshOutcome, String> {
    let refresh_token = match settings.refresh_token.clone() {
        Some(t) if !t.is_empty() => t,
        _ => return Ok(RefreshOutcome::Rejected("no refresh token stored".into())),
    };

    let mut clients: Vec<String> = vec![settings.refresh_client_id().to_string()];
    let api_client = settings.api_client_id().to_string();
    if api_client != settings.refresh_client_id() {
        clients.push(api_client);
    }

    let mut last_error: Option<String> = None;
    let mut dead_token: Option<String> = None;
    for client_id in clients {
        let token = post_token_form(
            http,
            settings,
            &[
                ("grant_type", "refresh_token"),
                ("client_id", client_id.as_str()),
                ("client_secret", settings.client_secret.as_str()),
                ("refresh_token", refresh_token.as_str()),
            ],
        );

        match token {
            Ok(t) => {
                apply_token(settings, t);
                if client_id != settings.refresh_client_id {
                    // Remember which client actually owns the refresh token.
                    settings.refresh_client_id = client_id;
                }
                return Ok(RefreshOutcome::Refreshed);
            }
            Err(e) => {
                if refresh_token_rejected(&e) || e.contains("invalid_grant") {
                    // The token itself is dead; trying other client ids cannot help.
                    dead_token = Some(e);
                    break;
                }
                last_error = Some(e);
            }
        }
    }

    match dead_token {
        Some(reason) => Ok(RefreshOutcome::Rejected(reason)),
        None => Err(last_error.unwrap_or_else(|| "refresh failed".to_string())),
    }
}

/// Reads a password from the terminal without echoing it.
pub fn read_password(prompt: &str) -> Result<String, String> {
    print!("{prompt}");
    std::io::stdout().flush().ok();

    if std::io::stdin().is_terminal() {
        let mut term = TerminalMode::enter()?;
        let mut line = String::new();
        let read = std::io::stdin().lock().read_line(&mut line);
        term.restore();
        println!();
        read.map_err(|e| format!("cannot read password: {e}"))?;
        Ok(line.trim_end_matches(['\r', '\n']).to_string())
    } else {
        // Piped stdin (`echo pass | afina login`) — no echo to disable anyway.
        let mut line = String::new();
        std::io::stdin()
            .lock()
            .read_line(&mut line)
            .map_err(|e| format!("cannot read password: {e}"))?;
        Ok(line.trim_end_matches(['\r', '\n']).to_string())
    }
}

pub fn read_line(prompt: &str) -> Result<String, String> {
    if std::io::stdin().is_terminal() {
        print!("{prompt}");
        std::io::stdout().flush().ok();
    }
    let mut line = String::new();
    std::io::stdin()
        .lock()
        .read_line(&mut line)
        .map_err(|e| format!("cannot read input: {e}"))?;
    Ok(line.trim().to_string())
}

#[cfg(unix)]
struct TerminalMode {
    saved: Option<String>,
}

#[cfg(unix)]
impl TerminalMode {
    fn enter() -> Result<Self, String> {
        let saved = run_stty(&["-g"]).ok();
        match run_stty(&["-echo"]) {
            Ok(_) => Ok(Self { saved }),
            // No controlling terminal (e.g. piped) — carry on without echo control.
            Err(_) => Ok(Self { saved: None }),
        }
    }

    fn restore(&mut self) {
        if let Some(saved) = self.saved.take() {
            let _ = run_stty(&[&saved]);
        } else {
            let _ = run_stty(&["echo"]);
        }
    }
}

#[cfg(unix)]
impl Drop for TerminalMode {
    fn drop(&mut self) {
        self.restore();
    }
}

#[cfg(unix)]
fn run_stty(args: &[&str]) -> Result<String, String> {
    let out = std::process::Command::new("stty")
        .args(args)
        .stdin(std::process::Stdio::inherit())
        .output()
        .map_err(|e| e.to_string())?;
    if !out.status.success() {
        return Err(String::from_utf8_lossy(&out.stderr).trim().to_string());
    }
    Ok(String::from_utf8_lossy(&out.stdout).trim().to_string())
}

#[cfg(not(unix))]
struct TerminalMode;

#[cfg(not(unix))]
impl TerminalMode {
    fn enter() -> Result<Self, String> {
        Ok(Self)
    }
    fn restore(&mut self) {}
}

/// RFC 3986 percent encoding for `application/x-www-form-urlencoded` values.
pub fn percent_encode(input: &str) -> String {
    let mut out = String::with_capacity(input.len());
    for byte in input.as_bytes() {
        match byte {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'.' | b'_' | b'~' => {
                out.push(*byte as char)
            }
            b' ' => out.push('+'),
            other => out.push_str(&format!("%{other:02X}")),
        }
    }
    out
}

/// Base64url (unpadded) decode — enough to read JWT claims.
pub fn base64url_decode(input: &str) -> Option<Vec<u8>> {
    const TABLE: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
    let mut lookup = [255u8; 256];
    for (i, c) in TABLE.iter().enumerate() {
        lookup[*c as usize] = i as u8;
    }

    let mut bits: u32 = 0;
    let mut nbits: u32 = 0;
    let mut out = Vec::with_capacity(input.len() * 3 / 4);
    for c in input.bytes() {
        if c == b'=' {
            break;
        }
        // Accept standard base64 too.
        let c = if c == b'+' {
            b'-'
        } else if c == b'/' {
            b'_'
        } else {
            c
        };
        let v = *lookup.get(c as usize)?;
        if v == 255 {
            return None;
        }
        bits = (bits << 6) | v as u32;
        nbits += 6;
        if nbits >= 8 {
            nbits -= 8;
            out.push((bits >> nbits) as u8);
        }
    }
    Some(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn encodes_form_values() {
        assert_eq!(percent_encode("a b+c&d"), "a+b%2Bc%26d");
        assert_eq!(percent_encode("p@ss/word!"), "p%40ss%2Fword%21");
    }

    #[test]
    fn decodes_jwt_payload() {
        // {"sub":"abc"}
        let payload = base64url_decode("eyJzdWIiOiJhYmMifQ").unwrap();
        assert_eq!(String::from_utf8(payload).unwrap(), r#"{"sub":"abc"}"#);
    }

    #[test]
    fn detects_dead_refresh_tokens() {
        assert!(refresh_token_rejected(
            r#"{"error":"invalid_grant","error_description":"Token is not active"}"#
        ));
        assert!(!refresh_token_rejected(r#"{"error":"server_error"}"#));
    }
}
