//! Thin client for the AfinApp API service (`AfinApp.ApiService`).

use serde::de::{self, Deserializer, Visitor};
use serde::Deserialize;
use ureq::{Agent, Response};

use crate::auth::agent;
use crate::config::Settings;

#[derive(Debug, Clone, Deserialize)]
pub struct Transaction {
    pub id: String,
    /// Keycloak subject of the user who owns the row.
    #[serde(rename = "ownerId", default)]
    pub owner_id: String,
    #[serde(rename = "accountId")]
    pub account_id: String,
    #[serde(rename = "categoryId")]
    pub category_id: Option<String>,
    pub amount: f64,
    /// ISO-8601 timestamp, e.g. `2026-11-14T09:30:00`.
    pub date: String,
    pub description: String,
    /// `Income` / `Expense` / `Transfer`, whatever wire format the API used.
    #[serde(rename = "type", deserialize_with = "de_transaction_type")]
    pub kind: String,
    #[serde(rename = "targetAccountId")]
    pub target_account_id: Option<String>,
    /// Id of the family member who made the transaction; `None` when unattributed.
    #[serde(rename = "actorUserId", default)]
    pub actor_user_id: Option<String>,
}

/// A family member a transaction can be attributed to (`GET /api/users`).
#[derive(Debug, Clone, Deserialize)]
pub struct User {
    pub id: String,
    #[serde(rename = "familyId", default)]
    pub family_id: String,
    #[serde(default)]
    pub email: String,
    #[serde(rename = "displayName", default)]
    pub display_name: String,
}

#[derive(Debug, Clone, Deserialize)]
pub struct Account {
    pub id: String,
    #[serde(rename = "familyId", default)]
    pub family_id: String,
    /// Keycloak subject of the user who owns the row.
    #[serde(rename = "ownerId", default)]
    pub owner_id: String,
    pub name: String,
    /// `Checking` / `Savings` / `Cash` / `CreditCard` / `Investment`.
    #[serde(rename = "type", deserialize_with = "de_account_type")]
    pub kind: String,
    pub currency: String,
    /// Opening balance; the running balance is this plus every transaction amount.
    #[serde(rename = "initialBalance", default)]
    pub initial_balance: f64,
}

#[derive(Debug, Clone, Deserialize)]
pub struct Category {
    pub id: String,
    /// Keycloak subject of the user who owns the row.
    #[serde(rename = "ownerId", default)]
    pub owner_id: String,
    pub name: String,
}

// ------------------------------------------------------------ enum fields ---
//
// ASP.NET serialises the `TransactionType` / `AccountType` enums as their numeric
// value (`"type": 1`), while the TypeScript frontend declares them as strings. Accept
// both so the client keeps working if the API switches to string enums later.

const TRANSACTION_TYPES: [&str; 3] = ["Income", "Expense", "Transfer"];
const ACCOUNT_TYPES: [&str; 5] = ["Checking", "Savings", "Cash", "CreditCard", "Investment"];

fn de_transaction_type<'de, D: Deserializer<'de>>(d: D) -> Result<String, D::Error> {
    enum_value(d, &TRANSACTION_TYPES)
}

fn de_account_type<'de, D: Deserializer<'de>>(d: D) -> Result<String, D::Error> {
    enum_value(d, &ACCOUNT_TYPES)
}

/// Accepts `1`, `"1"` or `"Expense"` and returns the canonical enum name.
fn enum_value<'de, D: Deserializer<'de>>(
    d: D,
    names: &'static [&'static str],
) -> Result<String, D::Error> {
    struct EnumVisitor(&'static [&'static str]);

    impl<'de> Visitor<'de> for EnumVisitor {
        type Value = String;

        fn expecting(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
            write!(
                f,
                "an enum index (0..{}) or one of {:?}",
                self.0.len(),
                self.0
            )
        }

        fn visit_u64<E: de::Error>(self, v: u64) -> Result<Self::Value, E> {
            self.0
                .get(v as usize)
                .map(|n| n.to_string())
                .ok_or_else(|| E::invalid_value(de::Unexpected::Unsigned(v), &self))
        }

        fn visit_i64<E: de::Error>(self, v: i64) -> Result<Self::Value, E> {
            if v < 0 {
                return Err(E::invalid_value(de::Unexpected::Signed(v), &self));
            }
            self.visit_u64(v as u64)
        }

        fn visit_str<E: de::Error>(self, v: &str) -> Result<Self::Value, E> {
            let trimmed = v.trim();
            if let Ok(n) = trimmed.parse::<u64>() {
                return self.visit_u64(n);
            }
            self.0
                .iter()
                .find(|name| name.eq_ignore_ascii_case(trimmed))
                .map(|name| name.to_string())
                .ok_or_else(|| E::unknown_variant(trimmed, self.0))
        }
    }

    d.deserialize_any(EnumVisitor(names))
}

/// Result of `POST /api/transactions/import`, mirroring `ImportResult` in the API.
#[derive(Debug, Clone, Deserialize)]
pub struct ImportResult {
    #[serde(default)]
    pub imported: u64,
    #[serde(default)]
    pub skipped: u64,
    #[serde(default)]
    pub transfers: u64,
    #[serde(default)]
    pub errors: Vec<String>,
}

impl ImportResult {
    pub fn is_clean(&self) -> bool {
        self.errors.is_empty()
    }
}

/// Why a call failed. Distinguishes "the token is not good" from everything else so
/// the caller knows when a refresh + retry is worth it.
#[derive(Debug)]
pub enum ApiError {
    Unauthorized(String),
    Status { code: u16, body: String },
    Transport(String),
    Decode(String),
}

impl std::fmt::Display for ApiError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            ApiError::Unauthorized(msg) => write!(f, "not authorized: {msg}"),
            ApiError::Status { code, body } => {
                let body = body.trim();
                if body.is_empty() {
                    write!(f, "API returned HTTP {code}")
                } else {
                    let snippet: String = body.chars().take(400).collect();
                    write!(f, "API returned HTTP {code}: {snippet}")
                }
            }
            ApiError::Transport(msg) => f.write_str(msg),
            ApiError::Decode(msg) => write!(f, "cannot decode API response: {msg}"),
        }
    }
}

impl ApiError {
    pub fn is_unauthorized(&self) -> bool {
        matches!(
            self,
            ApiError::Unauthorized(_) | ApiError::Status { code: 401, .. }
        )
    }
}

pub struct Api {
    http: Agent,
    base_url: String,
    token: String,
}

impl Api {
    pub fn new(settings: &Settings, token: String) -> Self {
        // Listing transactions returns *all* rows of the family, which can be sizeable.
        let http = agent();
        Self {
            http,
            base_url: settings.api_url.trim_end_matches('/').to_string(),
            token,
        }
    }

    fn get_json<T: for<'de> Deserialize<'de>>(&self, path: &str) -> Result<T, ApiError> {
        let url = format!("{}{}", self.base_url, path);
        let resp = self
            .http
            .get(&url)
            .set("Authorization", &format!("Bearer {}", self.token))
            .set("Accept", "application/json")
            .call();

        let resp: Response = match resp {
            Ok(r) => r,
            Err(ureq::Error::Status(code, r)) => {
                let body = r.into_string().unwrap_or_default();
                return Err(status_error(code, body));
            }
            Err(e) => {
                return Err(ApiError::Transport(format!(
                    "cannot reach the API service ({e})"
                )))
            }
        };

        resp.into_json::<T>()
            .map_err(|e| ApiError::Decode(e.to_string()))
    }

    /// `POST /api/transactions/import` with `ImportTransactionsRequest { csv }`.
    ///
    /// The API keeps a full copy of the document in memory, so the body is sent as-is
    /// (one JSON string field) exactly like the web frontend does.
    pub fn import_csv(&self, csv: &str) -> Result<ImportResult, ApiError> {
        let url = format!("{}/api/transactions/import", self.base_url);
        let body = serde_json::json!({ "csv": csv }).to_string();

        let resp = self
            .http
            .post(&url)
            .set("Authorization", &format!("Bearer {}", self.token))
            .set("Accept", "application/json")
            .set("Content-Type", "application/json")
            .send_string(&body);

        let resp: Response = match resp {
            Ok(r) => r,
            Err(ureq::Error::Status(code, r)) => {
                let body = r.into_string().unwrap_or_default();
                return Err(status_error(code, body));
            }
            Err(e) => {
                return Err(ApiError::Transport(format!(
                    "cannot reach the API service ({e})"
                )))
            }
        };

        resp.into_json::<ImportResult>()
            .map_err(|e| ApiError::Decode(e.to_string()))
    }

    pub fn accounts(&self) -> Result<Vec<Account>, ApiError> {
        self.get_json("/api/accounts")
    }

    pub fn categories(&self) -> Result<Vec<Category>, ApiError> {
        self.get_json("/api/categories")
    }

    pub fn transactions(&self) -> Result<Vec<Transaction>, ApiError> {
        self.get_json("/api/transactions")
    }

    /// Family members of the signed-in user; used to resolve `actorUserId` to a name.
    pub fn users(&self) -> Result<Vec<User>, ApiError> {
        self.get_json("/api/users")
    }
}

/// Maps a non-2xx response to the right error kind (401/403 mean "refresh and retry").
fn status_error(code: u16, body: String) -> ApiError {
    match code {
        401 => ApiError::Unauthorized(body.trim().to_string()),
        403 => ApiError::Unauthorized(if body.trim().is_empty() {
            "forbidden (403)".to_string()
        } else {
            body.trim().to_string()
        }),
        _ => ApiError::Status { code, body },
    }
}

/// Parses the date part of an API timestamp (`2026-11-14` or `2026-11-14T09:30:00`).
pub fn transaction_day(raw: &str) -> Option<crate::date::CivilDate> {
    let head = raw.split(['T', ' ']).next()?;
    let mut parts = head.split('-');
    let year: i64 = parts.next()?.parse().ok()?;
    let month: u32 = parts.next()?.parse().ok()?;
    let day: u32 = parts.next()?.parse().ok()?;
    crate::date::CivilDate::new(year, month, day)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn deserializes_import_result() {
        let r: ImportResult = serde_json::from_str(
            r#"{"imported":12,"skipped":3,"transfers":2,"errors":["Line 7: invalid amount 'x'."]}"#,
        )
        .unwrap();
        assert_eq!(r.imported, 12);
        assert_eq!(r.skipped, 3);
        assert_eq!(r.transfers, 2);
        assert_eq!(r.errors.len(), 1);
        assert!(!r.is_clean());

        // A bare/missing payload must not explode.
        let r: ImportResult = serde_json::from_str("{}").unwrap();
        assert_eq!(r.imported, 0);
        assert!(r.is_clean());
    }

    #[test]
    fn parses_dates_from_api() {
        let d = transaction_day("2026-11-14T09:30:00").unwrap();
        assert_eq!(d.to_iso(), "2026-11-14");
        let d = transaction_day("2026-01-02").unwrap();
        assert_eq!(d.to_iso(), "2026-01-02");
        assert!(transaction_day("garbage").is_none());
    }

    #[test]
    fn deserializes_transaction() {
        let t: Transaction = serde_json::from_str(
            r#"{"id":"1","accountId":"a","categoryId":null,"actorUserId":null,
                "amount":-12.5,"date":"2026-11-14T00:00:00","description":"coffee",
                "type":"Expense","targetAccountId":null}"#,
        )
        .unwrap();
        assert_eq!(t.amount, -12.5);
        assert_eq!(t.kind, "Expense");
        assert!(t.actor_user_id.is_none());
    }

    #[test]
    fn deserializes_actor_and_users() {
        let t: Transaction = serde_json::from_str(
            r#"{"id":"1","accountId":"a","categoryId":null,"amount":-12.5,
                "date":"2026-11-14T00:00:00","description":"coffee","type":"Expense",
                "targetAccountId":null,"ownerId":"kc","actorUserId":"u-1"}"#,
        )
        .unwrap();
        assert_eq!(t.actor_user_id.as_deref(), Some("u-1"));
        assert_eq!(t.owner_id, "kc");

        // A missing field must stay `None` rather than fail the whole list.
        let t: Transaction = serde_json::from_str(
            r#"{"id":"1","accountId":"a","amount":1,"date":"2026-01-01",
                "description":"","type":0}"#,
        )
        .unwrap();
        assert!(t.actor_user_id.is_none());

        let u: User = serde_json::from_str(
            r#"{"id":"u-1","familyId":"f","email":"anna@example.com",
                "displayName":"Anna"}"#,
        )
        .unwrap();
        assert_eq!(u.display_name, "Anna");
        assert_eq!(u.email, "anna@example.com");
    }

    #[test]
    fn deserializes_numeric_enum_fields() {
        // What the .NET API actually sends today.
        let t: Transaction = serde_json::from_str(
            r#"{"id":"1","accountId":"a","categoryId":null,"actorUserId":null,
                "amount":-12.5,"date":"2023-07-08T13:23:49+03:00","description":"coffee",
                "type":1,"targetAccountId":null}"#,
        )
        .unwrap();
        assert_eq!(t.kind, "Expense");

        let a: Account = serde_json::from_str(
            r#"{"id":"a","familyId":"f","name":"Credit Card","type":3,
                "currency":"RUB","initialBalance":0}"#,
        )
        .unwrap();
        assert_eq!(a.kind, "CreditCard");

        let c: Category =
            serde_json::from_str(r##"{"id":"c","name":"Food","type":0,"hexColor":"#fff"}"##)
                .unwrap();
        assert_eq!(c.name, "Food");
    }

    #[test]
    fn accepts_string_enums_and_rejects_unknown() {
        let t: Transaction = serde_json::from_str(
            r#"{"id":"1","accountId":"a","categoryId":null,"amount":1,"date":"2026-01-01",
                "description":"","type":"transfer","targetAccountId":"b"}"#,
        )
        .unwrap();
        assert_eq!(t.kind, "Transfer");

        let t: Transaction = serde_json::from_str(
            r#"{"id":"1","accountId":"a","categoryId":null,"amount":1,"date":"2026-01-01",
                "description":"","type":2,"targetAccountId":null}"#,
        )
        .unwrap();
        assert_eq!(t.kind, "Transfer");

        let bad = serde_json::from_str::<Transaction>(
            r#"{"id":"1","accountId":"a","categoryId":null,"amount":1,"date":"2026-01-01",
                "description":"","type":9,"targetAccountId":null}"#,
        );
        assert!(bad.is_err());

        let bad = serde_json::from_str::<Account>(
            r#"{"id":"a","familyId":"f","name":"x","type":"Banana","currency":"RUB","initialBalance":0}"#,
        );
        assert!(bad.is_err());
    }
}
