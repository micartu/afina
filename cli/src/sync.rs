//! `afina --sync` — reconciles the local database with the API service, in both
//! directions.
//!
//! This is the **only** command that touches the network. It first pulls what the cloud
//! has and the local database lacks (step 0), then pushes what the local database has and
//! the cloud lacks. The pull runs first so a locally created transaction can refer to an
//! account or category that only ever existed in the cloud.
//!
//! 0. accounts, categories, users and transactions are read back (`GET /api/...`) and any
//!    record with an unknown id is stored locally, marked `synced`;
//! 1. accounts the server has never seen are created (`POST /api/accounts`); the API
//!    assigns the id, which is stored in `server_id` so local rows can be rewritten;
//! 2. accounts whose name is not mapped yet are resolved against `GET /api/accounts` — this
//!    is how a locally created name (`Sber PDF`, `Cash`, …) maps onto an account the server
//!    already knows instead of duplicating it;
//! 3. categories are resolved by name against `GET /api/categories`, or created
//!    (`POST /api/categories`) when unknown;
//! 4. transactions are created (`POST /api/transactions`) with their client-generated id,
//!    so a re-run never duplicates one.
//!
//! Every accepted row is committed immediately, so an interrupted sync simply resumes on
//! the next run. A rejected row is reported and left `synced = 0`.

use std::collections::HashMap;

use crate::api::{Account, Api, ApiError, Category, Transaction};
use crate::store::Store;

/// What one `--sync` run did.
#[derive(Debug, Default)]
pub struct SyncReport {
    pub accounts_created: u64,
    pub accounts_mapped: u64,
    pub categories_created: u64,
    pub categories_mapped: u64,
    pub transactions_sent: u64,
    /// Records the cloud had and the local database did not.
    pub accounts_pulled: u64,
    pub categories_pulled: u64,
    pub transactions_pulled: u64,
    pub users_pulled: u64,
    /// Rows left local because an account or category they need is not on the server yet.
    pub blocked: u64,
    /// Failures, one line per row.
    pub errors: Vec<String>,
    /// The API rejected the access token, so nothing could be uploaded. The caller
    /// refreshes the token and runs the sync again.
    pub unauthorized: bool,
}

impl SyncReport {
    pub fn is_clean(&self) -> bool {
        self.errors.is_empty()
    }

    /// Folds a failed request into the report. A rejected token is not a row-level
    /// problem, so it is flagged for a retry instead of being listed as an error.
    fn record(&mut self, error: ApiError, context: String) {
        if error.is_unauthorized() {
            self.unauthorized = true;
            return;
        }
        self.errors.push(format!("{context}: {error}"));
    }
}

pub fn run(store: &Store, api: &Api) -> Result<SyncReport, String> {
    let mut report = SyncReport::default();

    // ---- 0. pull: store what the cloud has and this machine does not --------------
    pull(store, api, &mut report)?;
    if report.unauthorized {
        // Nothing else can work without a token; the caller refreshes and retries.
        return Ok(report);
    }

    // ---- 1. accounts: every local account must end up with a server id ------------
    // The cloud is the only writer of accounts, but nobody else creates the ones that
    // exist only on this machine, so an unmatched local account is created here.
    let remote_accounts = match api.accounts() {
        Ok(remote) => remote,
        Err(e) => {
            report.record(e, "cannot list accounts".to_string());
            Vec::new()
        }
    };
    for account in store.account_rows()? {
        // Already paired with a server account: nothing to do.
        if account.server_id.is_some() {
            continue;
        }
        // The server may already know this account under the same name (created by the
        // web app or another device): adopt its id instead of duplicating the account.
        if let Some(server) = find_by_name(&remote_accounts, &account.name, |a| &a.name) {
            store.map_account(&account.id, &server.id)?;
            report.accounts_mapped += 1;
            continue;
        }
        let local = Account {
            id: account.id.clone(),
            family_id: String::new(),
            owner_id: String::new(),
            name: account.name.clone(),
            kind: account.kind.clone(),
            currency: account.currency.clone(),
            initial_balance: account.initial_balance,
        };
        match api.create_account(&local) {
            Ok(created) => {
                store.map_account(&account.id, &created.id)?;
                report.accounts_created += 1;
            }
            Err(e) => report.record(
                e,
                format!("account '{}' could not be created", account.name),
            ),
        }
    }

    // ---- 2. categories: same rule -------------------------------------------------
    let remote_categories = match api.categories() {
        Ok(remote) => remote,
        Err(e) => {
            report.record(e, "cannot list categories".to_string());
            Vec::new()
        }
    };
    for category in store.category_rows()? {
        if category.server_id.is_some() {
            continue;
        }
        if let Some(server) = find_by_name(&remote_categories, &category.name, |c| &c.name) {
            store.map_category(&category.id, &server.id)?;
            report.categories_mapped += 1;
            continue;
        }
        let local = Category {
            id: category.id.clone(),
            owner_id: String::new(),
            name: category.name.clone(),
            kind: category.kind.clone(),
            hex_color: category.hex_color.clone(),
        };
        match api.create_category(&local) {
            Ok(created) => {
                store.map_category(&category.id, &created.id)?;
                report.categories_created += 1;
            }
            Err(e) => report.record(
                e,
                format!("category '{}' could not be created", category.name),
            ),
        }
    }

    // ---- 4. transactions ----------------------------------------------------------
    let account_ids = server_ids(
        &store.account_rows()?,
        |a| &a.id,
        |a| a.server_id.as_deref(),
    );
    let category_ids = server_ids(
        &store.category_rows()?,
        |c| &c.id,
        |c| c.server_id.as_deref(),
    );

    for row in store.unsynced_transactions()? {
        let Some(account_id) = account_ids.get(&row.account_id).cloned() else {
            report.blocked += 1;
            continue;
        };
        let category_id = match row.category_id.as_deref() {
            Some(local) => match category_ids.get(local).cloned() {
                Some(server) => Some(server),
                None => {
                    report.errors.push(format!(
                        "transaction {} waits for its category {local}, which is not on the server",
                        row.id
                    ));
                    report.blocked += 1;
                    continue;
                }
            },
            None => None,
        };
        // The destination of a transfer only exists on the server once both accounts do.
        let target_account_id = match row.target_account_id.as_deref() {
            Some(local) => match account_ids.get(local).cloned() {
                Some(server) => Some(server),
                None => {
                    report.errors.push(format!(
                        "transaction {} waits for the target account {local}, which is not on the server",
                        row.id
                    ));
                    report.blocked += 1;
                    continue;
                }
            },
            None => None,
        };

        let remote = Transaction {
            id: row.id.clone(),
            owner_id: String::new(),
            account_id,
            category_id,
            amount: row.amount,
            date: row.date.clone(),
            description: row.description.clone(),
            kind: row.kind.clone(),
            target_account_id,
            actor_user_id: row.actor_user_id.clone(),
        };

        match api.create_transaction(&remote) {
            Ok(_) => {
                store.mark_transaction_synced(&row.id)?;
                report.transactions_sent += 1;
            }
            // A row the API already has (same client id) is as good as synced.
            Err(ApiError::Status { code: 409, .. }) => {
                store.mark_transaction_synced(&row.id)?;
                report.transactions_sent += 1;
            }
            Err(e) => {
                // The API answers 500 rather than 409 when the client-generated id is
                // already taken, so a failed insert may simply mean the row is there.
                // Asking for it by id turns that into a plain "already synced".
                if e.is_server_error() && api.transaction_exists(&row.id) {
                    store.mark_transaction_synced(&row.id)?;
                    report.transactions_sent += 1;
                    continue;
                }
                report.record(
                    e,
                    format!(
                        "transaction {} ({} {}) could not be sent",
                        row.id, row.date, row.description
                    ),
                )
            }
        }
    }

    // Remember when this ran, so `--status` can show it.
    store.set_meta("last_sync_at", &crate::config::now_unix().to_string())?;

    Ok(report)
}

/// Copies cloud records that are missing locally into the database, marked `synced`.
///
/// The API is the source of truth for anything this machine has never seen — a transaction
/// entered in the web app, an account created on another device. Records that already exist
/// locally are left untouched, so a local row that is still pending is never overwritten by
/// the older cloud version of itself.
fn pull(store: &Store, api: &Api, report: &mut SyncReport) -> Result<(), String> {
    match api.accounts() {
        Ok(accounts) => {
            let known: std::collections::HashSet<String> =
                store.account_rows()?.into_iter().map(|a| a.id).collect();
            for account in accounts {
                if known.contains(&account.id) {
                    continue;
                }
                store.upsert_account(&account, true)?;
                report.accounts_pulled += 1;
            }
        }
        Err(e) => report.record(e, "cannot pull accounts".to_string()),
    }

    match api.categories() {
        Ok(categories) => {
            let known: std::collections::HashSet<String> =
                store.category_rows()?.into_iter().map(|c| c.id).collect();
            for category in categories {
                if known.contains(&category.id) {
                    continue;
                }
                store.upsert_category(&category, true)?;
                report.categories_pulled += 1;
            }
        }
        Err(e) => report.record(e, "cannot pull categories".to_string()),
    }

    // Users are informational (they resolve `--filter user=...`), so a missing endpoint is
    // not worth failing a sync over.
    if let Ok(users) = api.users() {
        let known: std::collections::HashSet<String> =
            store.users()?.into_iter().map(|u| u.id).collect();
        for user in users {
            if known.contains(&user.id) {
                continue;
            }
            store.upsert_user(&user)?;
            report.users_pulled += 1;
        }
    }

    match api.transactions() {
        Ok(transactions) => {
            let known: std::collections::HashSet<String> =
                store.transactions()?.into_iter().map(|t| t.id).collect();
            for transaction in transactions {
                if known.contains(&transaction.id) {
                    continue;
                }
                store.upsert_transaction(&transaction, true)?;
                report.transactions_pulled += 1;
            }
        }
        Err(e) => report.record(e, "cannot pull transactions".to_string()),
    }

    Ok(())
}

/// Local id -> server id, for every row that has been mapped.
fn server_ids<T>(
    rows: &[T],
    local: impl Fn(&T) -> &String,
    server: impl Fn(&T) -> Option<&str>,
) -> HashMap<String, String> {
    rows.iter()
        .filter_map(|row| server(row).map(|s| (local(row).clone(), s.to_string())))
        .collect()
}

/// Exact name first, then a case-insensitive match; never guess beyond that.
fn find_by_name<'a, T>(
    items: &'a [T],
    name: &str,
    name_of: impl Fn(&T) -> &String,
) -> Option<&'a T> {
    let wanted = name.trim();
    items
        .iter()
        .find(|item| name_of(item).trim() == wanted)
        .or_else(|| {
            items
                .iter()
                .find(|item| name_of(item).trim().eq_ignore_ascii_case(wanted))
        })
}

/// Human-readable summary of a sync run.
pub fn render(report: &SyncReport) -> String {
    let mut out = format!(
        "synced {} transaction(s), {} account(s) created ({} mapped by name), \
         {} categor(y/ies) created ({} mapped by name)\n",
        report.transactions_sent,
        report.accounts_created,
        report.accounts_mapped,
        report.categories_created,
        report.categories_mapped,
    );
    let pulled = report.accounts_pulled
        + report.categories_pulled
        + report.transactions_pulled
        + report.users_pulled;
    if pulled > 0 {
        out.push_str(&format!(
            "pulled {} record(s) the cloud had: {} transaction(s), {} account(s), \
             {} categor(y/ies), {} user(s)\n",
            pulled,
            report.transactions_pulled,
            report.accounts_pulled,
            report.categories_pulled,
            report.users_pulled,
        ));
    }
    if report.blocked > 0 {
        out.push_str(&format!(
            "{} row(s) stayed local because an account or category they need is not on the server yet\n",
            report.blocked
        ));
    }
    if !report.errors.is_empty() {
        out.push_str(&format!("\n{} problem(s):\n", report.errors.len()));
        for error in report.errors.iter().take(20) {
            out.push_str(&format!("  · {error}\n"));
        }
        if report.errors.len() > 20 {
            out.push_str(&format!("  ⋯ {} more\n", report.errors.len() - 20));
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    fn account(name: &str) -> Account {
        Account {
            id: name.to_lowercase(),
            family_id: String::new(),
            owner_id: String::new(),
            name: name.to_string(),
            kind: "Checking".to_string(),
            currency: "RUB".to_string(),
            initial_balance: 0.0,
        }
    }

    #[test]
    fn matches_exact_before_case_insensitive() {
        let items = vec![account("cash"), account("Cash")];
        let hit = find_by_name(&items, "Cash", |a| &a.name).unwrap();
        assert_eq!(hit.name, "Cash");
        let hit = find_by_name(&items, " CASH ", |a| &a.name).unwrap();
        assert_eq!(hit.name, "cash");
        assert!(find_by_name(&items, "Credit", |a| &a.name).is_none());
    }

    #[test]
    fn renders_a_clean_report() {
        let report = SyncReport {
            transactions_sent: 3,
            accounts_created: 1,
            ..Default::default()
        };
        let text = render(&report);
        assert!(text.contains("synced 3 transaction(s)"));
        assert!(!text.contains("problem(s)"));
    }

    #[test]
    fn renders_blocked_rows_and_errors() {
        let report = SyncReport {
            blocked: 2,
            errors: vec!["boom".to_string()],
            ..Default::default()
        };
        let text = render(&report);
        assert!(text.contains("2 row(s) stayed local"));
        assert!(text.contains("1 problem(s)"));
        assert!(!report.is_clean());
    }
}
