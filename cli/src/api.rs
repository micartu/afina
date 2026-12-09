//! Thin client for the AfinApp API service (`AfinApp.ApiService`).

use serde::de::{self, Deserializer, Visitor};
use serde::Deserialize;
use ureq::{Agent, Response};

use crate::auth::agent;
use crate::config::Settings;

#[derive(Debug, Clone, Deserialize)]
pub struct Transaction {
    /// Only meaningful for rows read from the API; local rows leave it empty.
    #[allow(dead_code)]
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
    /// `Income` / `Expense` / `Transfer`; defaults to `Expense` when the API omits it.
    #[serde(
        rename = "type",
        default,
        deserialize_with = "de_optional_transaction_type"
    )]
    pub kind: String,
    /// Hex colour the API assigns when a category is created by an import.
    #[serde(rename = "hexColor", default = "default_category_color")]
    pub hex_color: String,
}

/// Colour the API uses for categories created implicitly (`TransactionImportBuilder`).
pub fn default_category_color() -> String {
    "#64748b".to_string()
}

// ------------------------------------------------------------ enum fields ---
//
// ASP.NET serialises the `TransactionType` / `AccountType` enums as their numeric
// value (`"type": 1`), while the TypeScript frontend declares them as strings. Accept
// both so the client keeps working if the API switches to string enums later.

const TRANSACTION_TYPES: [&str; 3] = ["Income", "Expense", "Transfer"];
const ACCOUNT_TYPES: [&str; 5] = ["Checking", "Savings", "Cash", "CreditCard", "Investment"];

/// Numeric wire value for an enum name.
///
/// The API serializes enums as **numbers** (`/api/transactions` returns `"type":1` for
/// `Expense`) because no `JsonStringEnumConverter` is registered on the server. Sending
/// the name is rejected while reading the body, so writes must use the same numbers the
/// reads produce. Unknown names fall back to the first entry.
fn enum_index(name: &str, names: &[&str]) -> u32 {
    names
        .iter()
        .position(|n| n.eq_ignore_ascii_case(name.trim()))
        .unwrap_or(0) as u32
}

/// `TransactionType` as the API expects it on the wire: `0` Income, `1` Expense,
/// `2` Transfer.
pub fn transaction_type_value(name: &str) -> u32 {
    enum_index(name, &TRANSACTION_TYPES)
}

/// `AccountType` as the API expects it on the wire.
pub fn account_type_value(name: &str) -> u32 {
    enum_index(name, &ACCOUNT_TYPES)
}

fn de_transaction_type<'de, D: Deserializer<'de>>(d: D) -> Result<String, D::Error> {
    enum_value(d, &TRANSACTION_TYPES)
}

fn de_account_type<'de, D: Deserializer<'de>>(d: D) -> Result<String, D::Error> {
    enum_value(d, &ACCOUNT_TYPES)
}

fn de_optional_transaction_type<'de, D: Deserializer<'de>>(d: D) -> Result<String, D::Error> {
    // `/api/categories` is not load-bearing for the local store; a category whose type
    // cannot be read must not fail the whole list, so anything unrecognised is treated as
    // an expense (the default the API itself uses for imported rows).
    let value = serde_json::Value::deserialize(d)?;
    let parsed = match value {
        serde_json::Value::Number(n) => n.as_u64().and_then(|i| TRANSACTION_TYPES.get(i as usize)),
        serde_json::Value::String(s) => {
            let trimmed = s.trim();
            match trimmed.parse::<u64>() {
                Ok(i) => TRANSACTION_TYPES.get(i as usize),
                Err(_) => TRANSACTION_TYPES
                    .iter()
                    .find(|name| name.eq_ignore_ascii_case(trimmed)),
            }
        }
        _ => None,
    };
    Ok(parsed
        .map(|n| n.to_string())
        .unwrap_or_else(|| "Expense".to_string()))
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
#[derive(Debug, Clone, Default, Deserialize)]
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
    /// The API rejected the access token, so refreshing it may help.
    pub fn is_unauthorized(&self) -> bool {
        matches!(self, ApiError::Unauthorized(_))
            || matches!(self, ApiError::Status { code: 401, .. })
    }

    /// The service failed while writing, which may still mean the row landed.
    pub fn is_server_error(&self) -> bool {
        matches!(self, ApiError::Status { code, .. } if *code >= 500)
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
        self.send::<T>(self.request("GET", path), None)
    }

    /// `POST path` with a JSON body, decoded into `T`.
    fn post_json<B: serde::Serialize, T: for<'de> Deserialize<'de>>(
        &self,
        path: &str,
        body: &B,
    ) -> Result<T, ApiError> {
        let payload = serde_json::to_string(body)
            .map_err(|e| ApiError::Decode(format!("cannot encode request body: {e}")))?;
        self.send(self.request("POST", path), Some(&payload))
    }

    fn request(&self, method: &str, path: &str) -> ureq::Request {
        let url = format!("{}{}", self.base_url, path);
        self.http
            .request(method, &url)
            .set("Authorization", &format!("Bearer {}", self.token))
            .set("Accept", "application/json")
    }

    fn send<T: for<'de> Deserialize<'de>>(
        &self,
        request: ureq::Request,
        body: Option<&str>,
    ) -> Result<T, ApiError> {
        let result = match body {
            Some(payload) => request
                .set("Content-Type", "application/json")
                .send_string(payload),
            None => request.call(),
        };

        let resp: Response = match result {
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

    /// `POST /api/transactions` with `CreateTransactionRequest`.
    ///
    /// The local id is sent as `id`, which the API accepts so an offline row keeps its
    /// identity once it reaches the cloud.
    pub fn create_transaction(&self, tx: &Transaction) -> Result<Transaction, ApiError> {
        let body = serde_json::json!({
            "id": tx.id,
            "accountId": tx.account_id,
            "categoryId": tx.category_id,
            "actorUserId": tx.actor_user_id,
            "amount": tx.amount,
            "date": tx.date,
            "description": tx.description,
            // Enums go over the wire as numbers; a name is rejected by the API.
            "type": transaction_type_value(&tx.kind),
            "targetAccountId": tx.target_account_id,
        });
        self.post_json("/api/transactions", &body)
    }

    /// `POST /api/accounts` with `CreateAccountRequest`.
    pub fn create_account(&self, account: &Account) -> Result<Account, ApiError> {
        let body = serde_json::json!({
            // `familyId` is deliberately not sent: the API service puts every account into the
            // household of the signed-in caller and ignores whatever the client asks for. An
            // imported account has no family of its own either, so it used to post an empty
            // string — which the API rejected with "The JSON value is not in a supported Guid
            // format" before the account could be created.
            "name": account.name,
            "type": account_type_value(&account.kind),
            "currency": account.currency,
            "initialBalance": account.initial_balance,
        });
        self.post_json("/api/accounts", &body)
    }

    /// `POST /api/categories` with `CreateCategoryRequest`.
    pub fn create_category(&self, category: &Category) -> Result<Category, ApiError> {
        let body = serde_json::json!({
            "name": category.name,
            // Same numeric enum encoding as transactions (`/api/categories` returns
            // `"type":1` for an Expense category).
            "type": transaction_type_value(&category.kind),
            "hexColor": category.hex_color,
        });
        self.post_json("/api/categories", &body)
    }

    /// `POST /api/users` with `CreateUserRequest`.
    ///
    /// The id is sent along: an imported payee is given an id while the machine is offline and
    /// every transaction of that payee already carries it. Letting the server pick a different id
    /// would leave those transactions pointing at a member it has never heard of, and it answers
    /// `400 "The family member does not belong to your family"` for each of them.
    pub fn create_user(&self, user: &User) -> Result<User, ApiError> {
        let body = serde_json::json!({
            "id": user.id,
            "displayName": user.display_name,
            "email": user.email,
        });
        self.post_json("/api/users", &body)
    }

    /// `POST /api/transactions/import` with `ImportTransactionsRequest { csv }`.
    ///
    pub fn accounts(&self) -> Result<Vec<Account>, ApiError> {
        self.get_json("/api/accounts")
    }

    pub fn categories(&self) -> Result<Vec<Category>, ApiError> {
        self.get_json("/api/categories")
    }

    /// Is this transaction id already on the server? Used to tell "the API failed" from
    /// "the row is already there", which the API reports the same way (HTTP 500).
    pub fn transaction_exists(&self, id: &str) -> bool {
        self.get_json::<serde_json::Value>(&format!("/api/transactions/{id}"))
            .is_ok()
    }

    /// Every transaction of the family, used to pull cloud rows into the local database.
    pub fn transactions(&self) -> Result<Vec<Transaction>, ApiError> {
        self.get_json("/api/transactions")
    }

    /// The family members, used to resolve the names an import attributes rows to.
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
    fn writes_enums_as_the_numbers_the_api_returns() {
        // The API registers no JsonStringEnumConverter, so `/api/transactions` answers
        // `"type":1` and rejects a request that sends `"type":"Expense"` with HTTP 400
        // "Failed to read parameter ... from the request body as JSON".
        assert_eq!(transaction_type_value("Income"), 0);
        assert_eq!(transaction_type_value("Expense"), 1);
        assert_eq!(transaction_type_value("Transfer"), 2);
        // Case and stray whitespace must not silently become Income.
        assert_eq!(transaction_type_value("expense"), 1);
        assert_eq!(transaction_type_value(" Transfer "), 2);

        assert_eq!(account_type_value("Checking"), 0);
        assert_eq!(account_type_value("Savings"), 1);
        assert_eq!(account_type_value("Cash"), 2);
        assert_eq!(account_type_value("CreditCard"), 3);
        assert_eq!(account_type_value("Investment"), 4);

        // Round-trip: what we write is what we read back.
        for (i, name) in TRANSACTION_TYPES.iter().enumerate() {
            assert_eq!(transaction_type_value(name), i as u32);
        }
        for (i, name) in ACCOUNT_TYPES.iter().enumerate() {
            assert_eq!(account_type_value(name), i as u32);
        }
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
