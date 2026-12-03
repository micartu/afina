//! Local transaction writes shared by `--import`, `--add` and `--sync`.
//!
//! Every row written here starts with `synced = 0`; only [`mark_synced`] flips that
//! marker, and only after the API service has accepted the row.

use rusqlite::{params, Transaction as SqlTx};

#[cfg(test)]
use crate::api::Transaction;

/// One transaction as stored locally, including its sync marker.
#[derive(Debug, Clone)]
pub struct LocalTransaction {
    pub id: String,
    pub account_id: String,
    pub category_id: Option<String>,
    pub actor_user_id: Option<String>,
    pub amount: f64,
    pub date: String,
    pub description: String,
    pub kind: String,
    pub target_account_id: Option<String>,
    pub synced: bool,
}

impl LocalTransaction {
    /// The record the API speaks in (`Transaction`), for reporting and for sync.
    #[cfg(test)]
    pub fn to_api(&self) -> Transaction {
        Transaction {
            id: self.id.clone(),
            owner_id: String::new(),
            account_id: self.account_id.clone(),
            category_id: self.category_id.clone(),
            amount: self.amount,
            date: self.date.clone(),
            description: self.description.clone(),
            kind: self.kind.clone(),
            target_account_id: self.target_account_id.clone(),
            actor_user_id: self.actor_user_id.clone(),
        }
    }
}

/// A new client-generated id. The API accepts it as the record id, so a row created
/// offline keeps its identity after the first sync.
pub fn new_id() -> String {
    uuid::Uuid::new_v4().to_string()
}

/// Inserts a transaction inside a SQL transaction, marked as not yet synced.
pub fn insert(tx: &SqlTx<'_>, local: &LocalTransaction) -> Result<(), String> {
    if local.description.trim().is_empty() {
        return Err("a transaction needs a non-empty description".to_string());
    }
    tx.execute(
        "INSERT INTO transactions (id, owner_id, account_id, category_id, amount, date, \
             description, kind, target_account_id, actor_user_id, synced, created_at) \
         VALUES (?1, '', ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11) \
         ON CONFLICT(id) DO UPDATE SET account_id = excluded.account_id, \
             category_id = excluded.category_id, amount = excluded.amount, \
             date = excluded.date, description = excluded.description, \
             kind = excluded.kind, target_account_id = excluded.target_account_id, \
             actor_user_id = excluded.actor_user_id",
        params![
            local.id,
            local.account_id,
            local.category_id,
            local.amount,
            local.date,
            local.description,
            local.kind,
            local.target_account_id,
            local.actor_user_id,
            i64::from(local.synced),
            crate::config::now_unix(),
        ],
    )
    .map_err(|e| format!("cannot store transaction {}: {e}", local.id))?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn local(id: &str, description: &str) -> LocalTransaction {
        LocalTransaction {
            id: id.into(),
            account_id: "acc".into(),
            category_id: None,
            actor_user_id: None,
            amount: -12.5,
            date: "2026-11-14T00:00:00".into(),
            description: description.into(),
            kind: "Expense".into(),
            target_account_id: None,
            synced: false,
        }
    }

    #[test]
    fn new_ids_are_unique_and_parseable() {
        let a = new_id();
        let b = new_id();
        assert_ne!(a, b);
        assert!(uuid::Uuid::parse_str(&a).is_ok(), "{a}");
    }

    #[test]
    fn converts_to_the_api_shape() {
        let local = local("t1", "coffee");
        let api = local.to_api();
        assert_eq!(api.id, "t1");
        assert_eq!(api.description, "coffee");
        assert_eq!(api.amount, -12.5);
        assert_eq!(api.kind, "Expense");
    }
}
