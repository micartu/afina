//! Local-first storage: `~/.config/afina/afina.db` (SQLite).
//!
//! The CLI reads **only** from this database. A run never needs a token, a network or a
//! reachable API service; the database is the source of truth for the reports and
//! balances the user sees.
//!
//! Every row carries `synced` / `dirty` markers so the local changes can be pushed later:
//!
//! | table          | markers                                                      |
//! | -------------- | ------------------------------------------------------------ |
//! | `transactions` | `synced` 1 = the API knows the row, 0 = still local only      |
//! | `accounts`     | `synced` (as above) + `name_synced` (false until the server   |
//! |                | has mapped the local name to a real account id)               |
//! | `categories`   | `synced`                                                      |
//! | `users`        | `synced` (read-only locally, filled from the API)             |
//!
//! `afina --sync` takes the rows with `synced = 0`, posts them to the API service and
//! flips the marker once the server has accepted (and assigned an id to) the record.
//! Nothing else touches the network.
//!
//! ## Why a local id rather than the server id
//!
//! Offline rows are created with a client-generated UUID (`uuid::Uuid::new_v4`), which the
//! API accepts as the record id (`CreateTransactionRequest.Id`), so a transaction keeps its
//! identity across the sync. Accounts and categories are created through endpoints without
//! a client id, so for those the server id is stored in `server_id` after the first sync and
//! referenced by it from then on.

use std::path::{Path, PathBuf};

use rusqlite::{params, Connection, OptionalExtension, Transaction as SqlTx};

use crate::api::{Account, Category, Transaction, User};
use crate::config;

/// Overrides the database location (`/tmp/afina-test.db` for tests and experiments).
pub const DB_PATH_ENV: &str = "AFINA_CLI_DB";

/// Column set of `transactions`, kept in one place so the SELECTs and the INSERTs agree.
pub const TRANSACTION_COLUMNS: &str = "id, owner_id, account_id, category_id, amount, date, \
     description, kind, target_account_id, actor_user_id, synced, created_at";

const SCHEMA: &str = r#"
PRAGMA journal_mode = WAL;
PRAGMA foreign_keys = ON;

CREATE TABLE IF NOT EXISTS meta (
    key   TEXT PRIMARY KEY,
    value TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS accounts (
    id             TEXT PRIMARY KEY,
    family_id      TEXT NOT NULL DEFAULT '',
    owner_id       TEXT NOT NULL DEFAULT '',
    name           TEXT NOT NULL,
    kind           TEXT NOT NULL DEFAULT 'Checking',
    currency       TEXT NOT NULL DEFAULT 'RUB',
    initial_balance REAL NOT NULL DEFAULT 0,
    synced         INTEGER NOT NULL DEFAULT 0,
    name_synced    INTEGER NOT NULL DEFAULT 0,
    server_id      TEXT,
    created_at     INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS accounts_name ON accounts (lower(name));

CREATE TABLE IF NOT EXISTS categories (
    id         TEXT PRIMARY KEY,
    owner_id   TEXT NOT NULL DEFAULT '',
    name       TEXT NOT NULL,
    kind       TEXT NOT NULL DEFAULT 'Expense',
    hex_color  TEXT NOT NULL DEFAULT '#64748b',
    synced     INTEGER NOT NULL DEFAULT 0,
    server_id  TEXT,
    created_at INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS categories_name ON categories (lower(name));

CREATE TABLE IF NOT EXISTS users (
    id           TEXT PRIMARY KEY,
    family_id    TEXT NOT NULL DEFAULT '',
    email        TEXT NOT NULL DEFAULT '',
    display_name TEXT NOT NULL DEFAULT '',
    synced       INTEGER NOT NULL DEFAULT 1,
    server_id    TEXT
);

CREATE TABLE IF NOT EXISTS transactions (
    id                TEXT PRIMARY KEY,
    owner_id          TEXT NOT NULL DEFAULT '',
    account_id        TEXT NOT NULL,
    category_id       TEXT,
    amount            REAL NOT NULL,
    date              TEXT NOT NULL,
    description       TEXT NOT NULL DEFAULT '',
    kind              TEXT NOT NULL DEFAULT 'Expense',
    target_account_id TEXT,
    actor_user_id     TEXT,
    synced            INTEGER NOT NULL DEFAULT 0,
    created_at        INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS transactions_date ON transactions (date);
CREATE INDEX IF NOT EXISTS transactions_account ON transactions (account_id);
CREATE INDEX IF NOT EXISTS transactions_unsynced ON transactions (synced);
"#;

/// One local-first database handle.
pub struct Store {
    conn: Connection,
    path: PathBuf,
}

impl Store {
    /// Opens (and, on first use, creates) the database.
    pub fn open() -> Result<Self, String> {
        Self::open_at(&Self::path())
    }

    pub fn open_at(path: &Path) -> Result<Self, String> {
        if let Some(parent) = path.parent() {
            if !parent.as_os_str().is_empty() {
                std::fs::create_dir_all(parent)
                    .map_err(|e| format!("cannot create {}: {e}", parent.display()))?;
            }
        }
        let conn =
            Connection::open(path).map_err(|e| format!("cannot open {}: {e}", path.display()))?;
        conn.execute_batch(SCHEMA)
            .map_err(|e| format!("cannot prepare {}: {e}", path.display()))?;
        Self::upgrade(&conn).map_err(|e| format!("cannot upgrade {}: {e}", path.display()))?;
        Ok(Self {
            conn,
            path: path.to_path_buf(),
        })
    }

    /// Brings a database written by an older version up to the current schema.
    ///
    /// `CREATE TABLE IF NOT EXISTS` leaves an existing table alone, so a column added after the
    /// fact never reaches a database that already exists. SQLite has no `ADD COLUMN IF NOT
    /// EXISTS`, hence the check against `pragma_table_info`.
    fn upgrade(conn: &Connection) -> Result<(), String> {
        let has_server_id: i64 = conn
            .query_row(
                "SELECT count(*) FROM pragma_table_info('users') WHERE name = 'server_id'",
                [],
                |r| r.get(0),
            )
            .map_err(|e| format!("cannot inspect the users table: {e}"))?;
        if has_server_id == 0 {
            conn.execute("ALTER TABLE users ADD COLUMN server_id TEXT", [])
                .map_err(|e| format!("cannot add users.server_id: {e}"))?;
        }
        Ok(())
    }

    /// `~/.config/afina/afina.db` (respects `$XDG_CONFIG_HOME` and `$AFINA_CLI_DB`).
    pub fn path() -> PathBuf {
        if let Ok(p) = std::env::var(DB_PATH_ENV) {
            if !p.trim().is_empty() {
                return PathBuf::from(p);
            }
        }
        config::config_dir().join("afina.db")
    }

    pub fn display_path(&self) -> String {
        self.path.display().to_string()
    }

    /// Opens an in-memory database (unit tests).
    #[cfg(test)]
    pub fn open_in_memory() -> Result<Self, String> {
        let conn = Connection::open_in_memory()
            .map_err(|e| format!("cannot open in-memory database: {e}"))?;
        conn.execute_batch(SCHEMA)
            .map_err(|e| format!("cannot prepare in-memory database: {e}"))?;
        Ok(Self {
            conn,
            path: PathBuf::from(":memory:"),
        })
    }

    pub fn transaction(&self) -> Result<SqlTx<'_>, String> {
        self.conn
            .unchecked_transaction()
            .map_err(|e| format!("cannot begin a transaction: {e}"))
    }

    // ----------------------------------------------------------- meta ---

    pub fn meta(&self, key: &str) -> Option<String> {
        self.conn
            .query_row("SELECT value FROM meta WHERE key = ?1", [key], |r| r.get(0))
            .optional()
            .ok()
            .flatten()
    }

    pub fn set_meta(&self, key: &str, value: &str) -> Result<(), String> {
        self.conn
            .execute(
                "INSERT INTO meta (key, value) VALUES (?1, ?2) \
                 ON CONFLICT(key) DO UPDATE SET value = excluded.value",
                params![key, value],
            )
            .map_err(|e| format!("cannot write meta '{key}': {e}"))?;
        Ok(())
    }

    // ------------------------------------------------ sync bookkeeping ---

    /// How many transactions the account already holds for this day and amount.
    ///
    /// An import needs the *number*, not just whether there is one: a file holding three
    /// identical coffees is three transactions, and comparing against a plain "is there one?"
    /// silently dropped all but the first (see [`crate::import`]).
    pub fn count_transactions(
        &self,
        day: &str,
        amount: f64,
        account_id: &str,
    ) -> Result<i64, String> {
        self.conn
            .query_row(
                "SELECT count(*) FROM transactions \
                 WHERE account_id = ?1 AND substr(date, 1, 10) = ?2 AND abs(amount - ?3) < 0.005",
                params![account_id, day, amount],
                |r| r.get(0),
            )
            .map_err(err)
    }

    /// Accounts with their sync flags, oldest first (the order they were created in).
    pub fn account_rows(&self) -> Result<Vec<AccountRow>, String> {
        let mut stmt = self
            .conn
            .prepare(
                "SELECT id, name, kind, currency, initial_balance, server_id \
                 FROM accounts ORDER BY created_at, rowid",
            )
            .map_err(err)?;
        let rows = stmt
            .query_map([], |r| {
                Ok(AccountRow {
                    id: r.get(0)?,
                    name: r.get(1)?,
                    kind: r.get(2)?,
                    currency: r.get(3)?,
                    initial_balance: r.get(4)?,
                    server_id: r.get(5)?,
                })
            })
            .map_err(err)?
            .collect::<Result<Vec<_>, _>>()
            .map_err(err)?;
        Ok(rows)
    }

    /// Categories with their sync flags, oldest first.
    pub fn category_rows(&self) -> Result<Vec<CategoryRow>, String> {
        let mut stmt = self
            .conn
            .prepare(
                "SELECT id, name, kind, hex_color, server_id FROM categories \
                 ORDER BY created_at, rowid",
            )
            .map_err(err)?;
        let rows = stmt
            .query_map([], |r| {
                Ok(CategoryRow {
                    id: r.get(0)?,
                    name: r.get(1)?,
                    kind: r.get(2)?,
                    hex_color: r.get(3)?,
                    server_id: r.get(4)?,
                })
            })
            .map_err(err)?
            .collect::<Result<Vec<_>, _>>()
            .map_err(err)?;
        Ok(rows)
    }

    /// Family members with their sync flags, so `--sync` can introduce the ones the API lacks.
    pub fn user_rows(&self) -> Result<Vec<UserRow>, String> {
        let mut stmt = self
            .conn
            .prepare(
                "SELECT id, email, display_name, server_id FROM users \
                 ORDER BY lower(display_name), id",
            )
            .map_err(err)?;
        let rows = stmt
            .query_map([], |r| {
                Ok(UserRow {
                    id: r.get(0)?,
                    email: r.get(1)?,
                    display_name: r.get(2)?,
                    server_id: r.get(3)?,
                })
            })
            .map_err(err)?
            .collect::<Result<Vec<_>, _>>()
            .map_err(err)?;
        Ok(rows)
    }

    /// Transactions still waiting for `--sync`, oldest first.
    pub fn unsynced_transactions(&self) -> Result<Vec<Transaction>, String> {
        let sql = format!(
            "SELECT {TRANSACTION_COLUMNS} FROM transactions WHERE synced = 0 \
             ORDER BY date, id"
        );
        let mut stmt = self.conn.prepare(&sql).map_err(err)?;
        let rows = stmt
            .query_map([], row_to_transaction)
            .map_err(err)?
            .collect::<Result<Vec<_>, _>>()
            .map_err(err)?;
        Ok(rows)
    }

    /// Records the server id of a local account. When the server account already existed
    /// under the same name, the local row keeps its id and only learns the server id; the
    /// flag says its name has been resolved so it is never created twice.
    pub fn map_account(&self, local_id: &str, server_id: &str) -> Result<(), String> {
        self.conn
            .execute(
                "UPDATE accounts SET server_id = ?2, synced = 1, name_synced = 1 WHERE id = ?1",
                params![local_id, server_id],
            )
            .map_err(|e| format!("cannot map account {local_id}: {e}"))?;
        Ok(())
    }

    /// Records the server id of a locally created category.
    pub fn map_category(&self, local_id: &str, server_id: &str) -> Result<(), String> {
        self.conn
            .execute(
                "UPDATE categories SET server_id = ?2, synced = 1 WHERE id = ?1",
                params![local_id, server_id],
            )
            .map_err(|e| format!("cannot map category {local_id}: {e}"))?;
        Ok(())
    }

    /// Records the server id of a family member this machine introduced.
    ///
    /// Unlike accounts and categories the id normally stays the same — the server accepts the
    /// client's id — but the mapping is kept so a member the server knows under another id still
    /// lines up with the transactions that were written against the local one.
    pub fn map_user(&self, local_id: &str, server_id: &str) -> Result<(), String> {
        self.conn
            .execute(
                "UPDATE users SET server_id = ?2, synced = 1 WHERE id = ?1",
                params![local_id, server_id],
            )
            .map_err(|e| format!("cannot map user {local_id}: {e}"))?;
        Ok(())
    }

    // ------------------------------------------------------- reading ---

    pub fn transactions(&self) -> Result<Vec<Transaction>, String> {
        let sql = format!("SELECT {TRANSACTION_COLUMNS} FROM transactions ORDER BY date, id");
        let mut stmt = self.conn.prepare(&sql).map_err(err)?;
        let rows = stmt
            .query_map([], row_to_transaction)
            .map_err(err)?
            .collect::<Result<Vec<_>, _>>()
            .map_err(err)?;
        Ok(rows)
    }

    pub fn accounts(&self) -> Result<Vec<Account>, String> {
        let mut stmt = self
            .conn
            .prepare(
                "SELECT id, family_id, owner_id, name, kind, currency, initial_balance \
                 FROM accounts ORDER BY lower(name), id",
            )
            .map_err(err)?;
        let rows = stmt
            .query_map([], |r| {
                Ok(Account {
                    id: r.get(0)?,
                    family_id: r.get(1)?,
                    owner_id: r.get(2)?,
                    name: r.get(3)?,
                    kind: r.get(4)?,
                    currency: r.get(5)?,
                    initial_balance: r.get(6)?,
                })
            })
            .map_err(err)?
            .collect::<Result<Vec<_>, _>>()
            .map_err(err)?;
        Ok(rows)
    }

    pub fn categories(&self) -> Result<Vec<Category>, String> {
        let mut stmt = self
            .conn
            .prepare(
                "SELECT id, owner_id, name, kind, hex_color FROM categories ORDER BY lower(name)",
            )
            .map_err(err)?;
        let rows = stmt
            .query_map([], |r| {
                Ok(Category {
                    id: r.get(0)?,
                    owner_id: r.get(1)?,
                    name: r.get(2)?,
                    kind: r.get(3)?,
                    hex_color: r.get(4)?,
                })
            })
            .map_err(err)?
            .collect::<Result<Vec<_>, _>>()
            .map_err(err)?;
        Ok(rows)
    }

    pub fn users(&self) -> Result<Vec<User>, String> {
        let mut stmt = self
            .conn
            .prepare(
                "SELECT id, family_id, email, display_name FROM users ORDER BY lower(display_name)",
            )
            .map_err(err)?;
        let rows = stmt
            .query_map([], |r| {
                Ok(User {
                    id: r.get(0)?,
                    family_id: r.get(1)?,
                    email: r.get(2)?,
                    display_name: r.get(3)?,
                })
            })
            .map_err(err)?
            .collect::<Result<Vec<_>, _>>()
            .map_err(err)?;
        Ok(rows)
    }

    /// Counts of the rows the next `--sync` would push, for `afina --status`/hints.
    pub fn pending(&self) -> Result<Pending, String> {
        let count = |sql: &str| -> Result<u64, String> {
            self.conn
                .query_row(sql, [], |r| r.get::<_, i64>(0))
                .map(|n| n.max(0) as u64)
                .map_err(err)
        };
        Ok(Pending {
            transactions: count("SELECT count(*) FROM transactions WHERE synced = 0")?,
            accounts: count("SELECT count(*) FROM accounts WHERE server_id IS NULL")?,
            categories: count("SELECT count(*) FROM categories WHERE server_id IS NULL")?,
        })
    }

    /// Inserts or replaces a transaction, with its sync marker.
    ///
    /// Local edits go through [`crate::transaction::insert`]; this is used to store rows
    /// pulled from the API. Re-storing a row on conflict leaves the existing `synced`
    /// marker alone, so a pending local row is never marked synced by a pull.
    pub fn upsert_transaction(&self, tx: &Transaction, synced: bool) -> Result<(), String> {
        self.conn
            .execute(
                "INSERT INTO transactions (id, owner_id, account_id, category_id, amount, date, \
                     description, kind, target_account_id, actor_user_id, synced, created_at) \
                 VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12) \
                 ON CONFLICT(id) DO UPDATE SET account_id = excluded.account_id, \
                     category_id = excluded.category_id, amount = excluded.amount, \
                     date = excluded.date, description = excluded.description, \
                     kind = excluded.kind, target_account_id = excluded.target_account_id, \
                     actor_user_id = excluded.actor_user_id",
                params![
                    tx.id,
                    tx.owner_id,
                    tx.account_id,
                    tx.category_id,
                    tx.amount,
                    tx.date,
                    tx.description,
                    tx.kind,
                    tx.target_account_id,
                    tx.actor_user_id,
                    i64::from(synced),
                    crate::config::now_unix(),
                ],
            )
            .map_err(|e| format!("cannot store transaction {}: {e}", tx.id))?;
        Ok(())
    }

    // ------------------------------------------------------- writing ---

    pub fn mark_transaction_synced(&self, id: &str) -> Result<(), String> {
        self.conn
            .execute("UPDATE transactions SET synced = 1 WHERE id = ?1", [id])
            .map_err(|e| format!("cannot mark transaction {id} as synced: {e}"))?;
        Ok(())
    }

    pub fn upsert_account(&self, account: &Account, synced: bool) -> Result<(), String> {
        self.conn
            .execute(
                "INSERT INTO accounts (id, family_id, owner_id, name, kind, currency, \
                     initial_balance, synced, name_synced, created_at) \
                 VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?8, ?9) \
                 ON CONFLICT(id) DO UPDATE SET family_id = excluded.family_id, \
                     owner_id = excluded.owner_id, name = excluded.name, \
                     kind = excluded.kind, currency = excluded.currency, \
                     initial_balance = excluded.initial_balance",
                params![
                    account.id,
                    account.family_id,
                    account.owner_id,
                    account.name,
                    account.kind,
                    account.currency,
                    account.initial_balance,
                    i64::from(synced),
                    crate::config::now_unix(),
                ],
            )
            .map_err(|e| format!("cannot store account {}: {e}", account.name))?;
        Ok(())
    }

    pub fn upsert_category(&self, category: &Category, synced: bool) -> Result<(), String> {
        self.conn
            .execute(
                "INSERT INTO categories (id, owner_id, name, kind, hex_color, synced, created_at) \
                 VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7) \
                 ON CONFLICT(id) DO UPDATE SET owner_id = excluded.owner_id, \
                     name = excluded.name",
                params![
                    category.id,
                    category.owner_id,
                    category.name,
                    category.kind,
                    category.hex_color,
                    i64::from(synced),
                    crate::config::now_unix(),
                ],
            )
            .map_err(|e| format!("cannot store category {}: {e}", category.name))?;
        Ok(())
    }

    pub fn upsert_user(&self, user: &User) -> Result<(), String> {
        self.conn
            .execute(
                "INSERT INTO users (id, family_id, email, display_name, synced) \
                 VALUES (?1, ?2, ?3, ?4, 1) \
                 ON CONFLICT(id) DO UPDATE SET family_id = excluded.family_id, \
                     email = excluded.email, display_name = excluded.display_name",
                params![user.id, user.family_id, user.email, user.display_name],
            )
            .map_err(|e| format!("cannot store user {}: {e}", user.display_name))?;
        Ok(())
    }
}

/// An account with its sync bookkeeping, as `--sync` needs it.
#[derive(Debug, Clone)]
pub struct AccountRow {
    pub id: String,
    pub name: String,
    pub kind: String,
    pub currency: String,
    pub initial_balance: f64,
    /// Id the API knows the account by; `None` means it has to be created there.
    pub server_id: Option<String>,
}

/// A category with its sync bookkeeping.
#[derive(Debug, Clone)]
pub struct CategoryRow {
    pub id: String,
    pub name: String,
    pub kind: String,
    pub hex_color: String,
    pub server_id: Option<String>,
}

/// A family member with its sync bookkeeping.
#[derive(Debug, Clone)]
pub struct UserRow {
    pub id: String,
    pub email: String,
    pub display_name: String,
    /// Id the API knows the member by; `None` means it has to be created there.
    pub server_id: Option<String>,
}

/// Rows waiting for `--sync`.
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
pub struct Pending {
    pub transactions: u64,
    pub accounts: u64,
    pub categories: u64,
}

impl Pending {
    pub fn is_empty(&self) -> bool {
        self.transactions == 0 && self.accounts == 0 && self.categories == 0
    }

    pub fn describe(&self) -> String {
        format!(
            "{} transaction(s), {} account(s), {} categor(y/ies)",
            self.transactions, self.accounts, self.categories
        )
    }
}

fn row_to_transaction(r: &rusqlite::Row<'_>) -> rusqlite::Result<Transaction> {
    Ok(Transaction {
        id: r.get(0)?,
        owner_id: r.get(1)?,
        account_id: r.get(2)?,
        category_id: r.get(3)?,
        amount: r.get(4)?,
        date: r.get(5)?,
        description: r.get(6)?,
        kind: r.get(7)?,
        target_account_id: r.get(8)?,
        actor_user_id: r.get(9)?,
    })
}

fn err(e: rusqlite::Error) -> String {
    format!("database error: {e}")
}

#[cfg(test)]
mod tests {
    use super::*;

    fn tx(id: &str, amount: f64) -> Transaction {
        Transaction {
            id: id.into(),
            owner_id: String::new(),
            account_id: "acc".into(),
            category_id: None,
            amount,
            date: "2026-11-02T00:00:00".into(),
            description: "coffee".into(),
            kind: "Expense".into(),
            target_account_id: None,
            actor_user_id: None,
        }
    }

    #[test]
    fn stores_and_reads_transactions() {
        let store = Store::open_in_memory().unwrap();
        store.upsert_transaction(&tx("t1", -10.0), false).unwrap();
        store.upsert_transaction(&tx("t2", -20.0), true).unwrap();
        let all = store.transactions().unwrap();
        assert_eq!(all.len(), 2);
        assert_eq!(all[0].id, "t1");
        assert_eq!(store.pending().unwrap().transactions, 1);
    }

    fn user(id: &str, name: &str) -> User {
        User {
            id: id.into(),
            family_id: String::new(),
            email: format!("{id}@local.afina"),
            display_name: name.into(),
        }
    }

    /// An import writes its members with a local id; until `--sync` has created them on the
    /// server they have no `server_id`, which is what makes the sync push them.
    #[test]
    fn users_start_unmapped_and_get_mapped() {
        let store = Store::open_in_memory().unwrap();
        store.upsert_user(&user("u-1", "olga")).unwrap();

        let rows = store.user_rows().unwrap();
        assert_eq!(rows.len(), 1);
        assert_eq!(rows[0].id, "u-1");
        assert_eq!(rows[0].display_name, "olga");
        assert!(rows[0].server_id.is_none());

        store.map_user("u-1", "u-1").unwrap();
        assert_eq!(
            store.user_rows().unwrap()[0].server_id.as_deref(),
            Some("u-1")
        );
    }

    /// The server may know the same person under a different id; the mapping is what lets the
    /// pending transactions be rewritten to it instead of being rejected.
    #[test]
    fn maps_a_user_to_a_different_server_id() {
        let store = Store::open_in_memory().unwrap();
        store.upsert_user(&user("local-olga", "olga")).unwrap();
        store.map_user("local-olga", "server-olga").unwrap();

        let rows = store.user_rows().unwrap();
        assert_eq!(rows[0].id, "local-olga");
        assert_eq!(rows[0].server_id.as_deref(), Some("server-olga"));
    }

    #[test]
    fn upsert_keeps_the_sync_marker() {
        let store = Store::open_in_memory().unwrap();
        store.upsert_transaction(&tx("t1", -10.0), false).unwrap();
        store.mark_transaction_synced("t1").unwrap();
        // Re-storing the same row must not make it pending again.
        store.upsert_transaction(&tx("t1", -12.0), false).unwrap();
        assert_eq!(store.pending().unwrap().transactions, 0);
        assert_eq!(store.transactions().unwrap()[0].amount, -12.0);
    }

    #[test]
    fn meta_roundtrip() {
        let store = Store::open_in_memory().unwrap();
        assert!(store.meta("last_sync").is_none());
        store.set_meta("last_sync", "42").unwrap();
        store.set_meta("last_sync", "43").unwrap();
        assert_eq!(store.meta("last_sync").as_deref(), Some("43"));
    }

    #[test]
    fn pending_accounts_until_the_server_knows_them() {
        let store = Store::open_in_memory().unwrap();
        let a = Account {
            id: "a1".into(),
            family_id: String::new(),
            owner_id: String::new(),
            name: "Cash".into(),
            kind: "Cash".into(),
            currency: "RUB".into(),
            initial_balance: 0.0,
        };
        store.upsert_account(&a, false).unwrap();
        assert_eq!(store.pending().unwrap().accounts, 1);
        // Only a server id settles the account; the local flags alone do not.
        store
            .conn
            .execute("UPDATE accounts SET synced = 1 WHERE id = 'a1'", [])
            .unwrap();
        assert_eq!(store.pending().unwrap().accounts, 1);
        store.map_account("a1", "srv-a1").unwrap();
        assert!(store.pending().unwrap().is_empty());
    }
}
