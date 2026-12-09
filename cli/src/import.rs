//! `afina --import <file.csv>` — turns a bank CSV export into local transactions.
//!
//! The parsing rules mirror the API's importer (`AfinApp.ApiService/Features/Transactions/
//! TransactionCsvParser.cs` + `TransactionImportBuilder.cs`) so a file imports to the same
//! shape locally as it did on the server:
//!
//! * `account` names a local account, created on first sight (as the API did);
//! * `category` names a local category, created on first sight;
//! * `payee` resolves to a family member (display name or e-mail local part), created when
//!   unknown;
//! * `Transfer In` / `Transfer Out` — looked for in *any* free-text column, because exports
//!   are ragged — turns a row into one leg of a transfer. The two legs are paired on
//!   magnitude + value date and stored together with opposite signs;
//! * a row that duplicates an existing transaction (same day, amount and account) is
//!   skipped, exactly like a re-import on the server.
//!
//! Everything written here is marked `synced = 0`, so `afina --sync` pushes it later.

use std::collections::HashMap;
use std::path::{Path, PathBuf};

use crate::api::ImportResult;
use crate::store::Store;
use crate::transaction::{self, LocalTransaction};

/// Column names the importer insists on (case/space insensitive).
const REQUIRED_COLUMNS: [&str; 3] = ["date", "account", "amount"];

const DATE_COLUMN: &str = "date";
const AMOUNT_COLUMN: &str = "amount";

/// Transfer markers as the bank writes them.
pub const TRANSFER_IN: &str = "Transfer In";
pub const TRANSFER_OUT: &str = "Transfer Out";

/// Largest difference between the two value dates of one transfer, in days. Mirrors
/// `TransactionImportBuilder.TransferPairWindowDays` on the API side.
const TRANSFER_PAIR_WINDOW_DAYS: i64 = 180;

/// A validated CSV document ready to be imported.
#[derive(Debug)]
pub struct CsvDocument {
    pub path: PathBuf,
    pub text: String,
    /// Data rows detected by the pre-flight.
    pub data_rows: usize,
    pub columns: Vec<String>,
    /// Pre-flight observations about transfer legs, e.g. an unpaired leg.
    pub warnings: Vec<String>,
}

/// Reads and sanity-checks the CSV before importing it.
pub fn load(path: &Path) -> Result<CsvDocument, String> {
    let bytes = std::fs::read(path).map_err(|e| format!("cannot read {}: {e}", path.display()))?;

    if bytes.is_empty() {
        return Err(format!("{} is empty", path.display()));
    }

    // Exports come from Excel as often as from the bank; tolerate a UTF-8 BOM.
    let text = String::from_utf8_lossy(strip_bom(&bytes)).into_owned();
    from_text(&text, path)
}

/// Validates CSV text that was produced elsewhere (e.g. the Sber PDF converter) as if it
/// had been read from `path`, so it goes through exactly the same importer.
pub fn from_text(text: &str, path: &Path) -> Result<CsvDocument, String> {
    if text.trim().is_empty() {
        return Err(format!("{} is empty", path.display()));
    }
    let text = text.to_string();
    let normalized = text.replace("\r\n", "\n").replace('\r', "\n");
    let lines: Vec<&str> = normalized.split('\n').collect();

    let header_index = find_header(&lines).ok_or_else(|| {
        format!(
            "{}: no header row found (expected a line with `date`, `account` and `amount`)",
            path.display()
        )
    })?;

    let columns: Vec<String> = split_line(lines[header_index])
        .iter()
        .map(|c| c.trim().trim_matches('"').to_string())
        .filter(|c| !c.is_empty())
        .collect();
    let lowered: Vec<String> = columns.iter().map(|c| normalize(c)).collect();

    let missing: Vec<&str> = REQUIRED_COLUMNS
        .iter()
        .copied()
        .filter(|need| !lowered.iter().any(|c| c == need))
        .collect();
    if !missing.is_empty() {
        return Err(format!(
            "{}: missing required column(s): {} (found: {})",
            path.display(),
            missing.join(", "),
            columns.join(", ")
        ));
    }

    let data_rows = lines[header_index + 1..]
        .iter()
        .filter(|l| !l.trim().is_empty())
        .filter(|l| !looks_like_header(l))
        .count();

    if data_rows == 0 {
        return Err(format!(
            "{}: the header is followed by no data rows",
            path.display()
        ));
    }

    Ok(CsvDocument {
        path: path.to_path_buf(),
        text,
        data_rows,
        columns,
        warnings: transfer_warnings(&lines[header_index + 1..], header_index + 2, &lowered),
    })
}

// ------------------------------------------------------------- importing ---

/// One parsed data row.
#[derive(Debug, Clone)]
struct Row {
    line: usize,
    /// Full value date plus time as the API stores it (`2026-11-07T17:07:00`).
    date: String,
    /// Day part (`2026-11-07`), used for the duplicate/transfer pairing keys.
    day: String,
    account: String,
    amount: f64,
    currency: String,
    category: Option<String>,
    payee: Option<String>,
    notes: Option<String>,
    location: Option<String>,
    parent: Option<String>,
    /// `Transfer In` / `Transfer Out` when the row is one leg of a transfer.
    marker: Option<&'static str>,
}

/// Imports `doc` into the local store. `dry_run` parses and reports without writing.
pub fn import(doc: &CsvDocument, store: &Store, dry_run: bool) -> Result<ImportResult, String> {
    let normalized = doc.text.replace("\r\n", "\n").replace('\r', "\n");
    let lines: Vec<&str> = normalized.split('\n').collect();
    let header_index = find_header(&lines).ok_or_else(|| {
        format!(
            "{}: no header row found (expected a line with `date`, `account` and `amount`)",
            doc.path.display()
        )
    })?;
    let columns: Vec<String> = split_line(lines[header_index])
        .iter()
        .map(|c| normalize(c))
        .collect();

    let mut result = ImportResult::default();
    let mut rows: Vec<Row> = Vec::new();

    for (offset, raw) in lines[header_index + 1..].iter().enumerate() {
        let line_number = header_index + offset + 2;
        if raw.trim().is_empty() || looks_like_header(raw) {
            continue;
        }
        let cells = split_line(raw);
        let get = |name: &str| -> String {
            columns
                .iter()
                .position(|c| c == name)
                .and_then(|i| cells.get(i))
                .map(|c| c.trim().to_string())
                .unwrap_or_default()
        };

        let date_text = get(DATE_COLUMN);
        let time_text = get("time");
        let account = get("account");
        let amount_text = get(AMOUNT_COLUMN);

        let Some((day, date)) = parse_date(&date_text, &time_text) else {
            result.errors.push(format!(
                "line {line_number}: invalid date/time '{date_text} {time_text}'."
            ));
            continue;
        };
        if account.is_empty() {
            result
                .errors
                .push(format!("line {line_number}: missing account."));
            continue;
        }
        let Some(amount) = parse_amount(&amount_text) else {
            result.errors.push(format!(
                "line {line_number}: invalid amount '{amount_text}'."
            ));
            continue;
        };
        if amount == 0.0 {
            continue;
        }

        // The marker is looked for in every free-text column: exports are ragged and put
        // it in `project`, `notes`, `location` or `parent` depending on the bank.
        let project = non_empty(get("project"));
        let mut notes = non_empty(get("notes"));
        let mut location = non_empty(get("location"));
        let parent = non_empty(get("parent"));
        let marker = [
            project.clone(),
            notes.clone(),
            location.clone(),
            parent.clone(),
        ]
        .into_iter()
        .flatten()
        .find_map(|v| transfer_marker(&v));

        let mut category = non_empty(get("category"));
        if marker.is_some() {
            // Transfer legs carry no category and no meaningful description.
            notes = None;
            location = None;
            category = None;
        } else if notes.is_none() && project.is_some() {
            // Short (card) rows stop one column early: the description sits in 'project'.
            notes = project;
        }

        rows.push(Row {
            line: line_number,
            date,
            day,
            account,
            amount,
            currency: non_empty(get("currency")).unwrap_or_else(|| "RUB".to_string()),
            category,
            payee: non_empty(get("payee")),
            notes,
            location,
            parent,
            marker,
        });
    }

    // 1. Pair the transfer legs. A leg is grouped by the sign of its amount (money leaving
    //    vs arriving), not by its marker — exactly like the API.
    let mut leaving: Vec<&Row> = Vec::new();
    let mut arriving: Vec<Row> = Vec::new();
    let mut plain: Vec<&Row> = Vec::new();
    for row in &rows {
        if row.marker.is_none() {
            plain.push(row);
        } else if row.amount < 0.0 {
            leaving.push(row);
        } else {
            arriving.push(row.clone());
        }
    }

    let mut pairs: Vec<(&Row, Row)> = Vec::new();
    for departure in leaving {
        let candidate = arriving
            .iter()
            .enumerate()
            .filter(|(_, arrival)| mirrors(departure, arrival))
            .min_by_key(|(_, arrival)| days_between(&departure.day, &arrival.day))
            .map(|(index, _)| index);
        match candidate {
            Some(index) => {
                let arrival = arriving.remove(index);
                pairs.push((departure, arrival));
            }
            None => result.errors.push(format!(
                "line {}: transfer of {} out of '{}' has no matching incoming leg.",
                departure.line, departure.amount, departure.account
            )),
        }
    }
    for arrival in &arriving {
        result.errors.push(format!(
            "line {}: transfer of {} into '{}' has no matching outgoing leg.",
            arrival.line, arrival.amount, arrival.account
        ));
    }

    let tx = if dry_run {
        None
    } else {
        Some(store.transaction()?)
    };
    let ctx = &mut ImportContext::load(store)?;

    for (out_row, in_row) in &pairs {
        let source = ctx.account(out_row)?;
        let target = ctx.account(in_row)?;
        let description = describe_row(out_row);

        let legs: [(&Row, &String, &String, f64, f64); 2] = [
            (
                out_row,
                &source,
                &target,
                -out_row.amount.abs(),
                out_row.amount,
            ),
            (
                in_row,
                &target,
                &source,
                in_row.amount.abs(),
                -in_row.amount.abs(),
            ),
        ];

        // Both legs are claimed together: if either one is already stored, this whole transfer
        // is a re-import and neither leg is written.
        // The two legs are claimed under the amount each one is *stored* with, because that is
        // what a later import of the same file will find in the database. Using anything else
        // (the raw row sign, say) makes the incoming leg collide with the outgoing one and lets
        // it swallow an unrelated plain row of the same amount on the same day.
        let claims: Vec<(&str, f64, &str)> = legs
            .iter()
            .map(|(row, from, _, amount, _)| (row.day.as_str(), *amount, from.as_str()))
            .collect();
        if !ctx.reserve_all(store, &claims)? {
            result.skipped += 2;
            continue;
        }

        let mut stored = Vec::new();
        for (row, from, to, amount, _) in legs {
            let local = LocalTransaction {
                id: transaction::new_id(),
                account_id: from.clone(),
                category_id: None,
                actor_user_id: ctx.user(row.payee.as_deref())?,
                amount,
                date: row.date.clone(),
                description: description.clone(),
                kind: "Transfer".to_string(),
                target_account_id: Some(to.clone()),
                synced: false,
            };
            stored.push(local);
        }

        for local in &stored {
            commit(tx.as_ref(), local, &mut result)?;
        }
        result.transfers += 1;
    }

    // 2. Everything else is a plain income/expense movement.
    for row in plain {
        let account = ctx.account(row)?;
        let kind = if row.amount > 0.0 {
            "Income"
        } else {
            "Expense"
        };
        if !ctx.reserve(store, &row.day, row.amount, &account)? {
            result.skipped += 1;
            continue;
        }
        let local = LocalTransaction {
            id: transaction::new_id(),
            account_id: account,
            category_id: ctx.category(row.category.as_deref(), kind)?,
            actor_user_id: ctx.user(row.payee.as_deref())?,
            amount: row.amount,
            date: row.date.clone(),
            description: describe_row(row),
            kind: kind.to_string(),
            target_account_id: None,
            synced: false,
        };
        commit(tx.as_ref(), &local, &mut result)?;
    }

    if let Some(tx) = tx {
        tx.commit()
            .map_err(|e| format!("cannot commit the import: {e}"))?;
    }
    ctx.finish(store, dry_run)?;
    Ok(result)
}

/// Counts a row as imported and, unless this is a dry run, writes it inside `tx`.
///
/// A dry run passes `None` and writes nothing at all — it only validates the file.
fn commit(
    tx: Option<&rusqlite::Transaction<'_>>,
    local: &LocalTransaction,
    result: &mut ImportResult,
) -> Result<(), String> {
    if let Some(tx) = tx {
        transaction::insert(tx, local)?;
    }
    result.imported += 1;
    Ok(())
}

/// Accounts, categories and users resolved while importing. New entries are buffered and
/// written once, so a dry run resolves the same names without touching the database.
struct ImportContext {
    accounts: HashMap<String, String>,
    categories: HashMap<(String, String), String>,
    users: HashMap<String, String>,
    new_accounts: Vec<crate::api::Account>,
    new_categories: Vec<crate::api::Category>,
    new_users: Vec<crate::api::User>,
    /// `(day, amount bits, account)` -> how many rows with that key the database already holds.
    existing_counts: HashMap<(String, u64, String), i64>,
    /// The same key -> how many the current file has claimed so far.
    reserved_counts: HashMap<(String, u64, String), i64>,
}

impl ImportContext {
    fn load(store: &Store) -> Result<Self, String> {
        let accounts = store
            .accounts()?
            .into_iter()
            .map(|a| (a.name.trim().to_string(), a.id))
            .collect();
        let categories = store
            .categories()?
            .into_iter()
            .map(|c| ((c.name.trim().to_lowercase(), c.kind), c.id))
            .collect();
        let users = store.users()?.into_iter().fold(
            HashMap::new(),
            |mut map: HashMap<String, String>, u| {
                map.entry(u.display_name.to_lowercase())
                    .or_insert(u.id.clone());
                if let Some(alias) = u.email.split('@').next() {
                    if !alias.is_empty() {
                        map.entry(alias.to_lowercase()).or_insert(u.id);
                    }
                }
                map
            },
        );
        Ok(Self {
            accounts,
            categories,
            users,
            new_accounts: Vec::new(),
            new_categories: Vec::new(),
            new_users: Vec::new(),
            existing_counts: HashMap::new(),
            reserved_counts: HashMap::new(),
        })
    }

    fn account(&mut self, row: &Row) -> Result<String, String> {
        let name = row.account.trim().to_string();
        if let Some(id) = self.accounts.get(&name) {
            return Ok(id.clone());
        }
        let id = transaction::new_id();
        self.accounts.insert(name.clone(), id.clone());
        self.new_accounts.push(crate::api::Account {
            id: id.clone(),
            family_id: String::new(),
            owner_id: String::new(),
            name,
            kind: "Checking".to_string(),
            currency: row.currency.clone(),
            initial_balance: 0.0,
        });
        Ok(id)
    }

    fn category(&mut self, name: Option<&str>, kind: &str) -> Result<Option<String>, String> {
        let Some(name) = name.map(str::trim).filter(|n| !n.is_empty()) else {
            return Ok(None);
        };
        let key = (name.to_lowercase(), kind.to_string());
        if let Some(id) = self.categories.get(&key) {
            return Ok(Some(id.clone()));
        }
        let id = transaction::new_id();
        self.categories.insert(key, id.clone());
        self.new_categories.push(crate::api::Category {
            id: id.clone(),
            owner_id: String::new(),
            name: name.to_string(),
            kind: kind.to_string(),
            hex_color: crate::api::default_category_color(),
        });
        Ok(Some(id))
    }

    fn user(&mut self, name: Option<&str>) -> Result<Option<String>, String> {
        let Some(name) = name.map(str::trim).filter(|n| !n.is_empty()) else {
            return Ok(None);
        };
        let key = name.to_lowercase();
        if let Some(id) = self.users.get(&key) {
            return Ok(Some(id.clone()));
        }
        let id = transaction::new_id();
        self.users.insert(key, id.clone());
        // The same convention the API uses for members created by an import.
        self.new_users.push(crate::api::User {
            id: id.clone(),
            family_id: String::new(),
            email: format!("{id}@local.afina"),
            display_name: name.to_string(),
        });
        Ok(Some(id))
    }

    /// Claims one occurrence of a row identity, or reports it as a re-import.
    ///
    /// A row is the same transaction when the account already has one with the same value date
    /// and amount — the identity the API uses too (`TransactionImportBuilder.RowKeyFor`).
    ///
    /// What matters is the *count*, not whether such a row exists. Three identical coffees on
    /// one day are three transactions; asking only "is there one already?" dropped all but the
    /// first and made the account sum wrong. The database's own count is the allowance, so
    /// re-importing the same file adds nothing while a file with a genuinely extra row still
    /// adds that row.
    fn reserve(
        &mut self,
        store: &Store,
        day: &str,
        amount: f64,
        account: &str,
    ) -> Result<bool, String> {
        let key = row_key(day, amount, account);
        if !self.existing_counts.contains_key(&key) {
            let count = store.count_transactions(day, amount, account)?;
            self.existing_counts.insert(key.clone(), count);
        }
        let existing = self.existing_counts[&key];
        let reserved = self.reserved_counts.entry(key.clone()).or_insert(0);
        *reserved += 1;
        // The first `existing` occurrences of a key are the ones already stored.
        Ok(*reserved > existing)
    }

    /// Reserves both legs of a transfer, or neither.
    ///
    /// A half-stored transfer would credit one account and leave the other untouched, so the
    /// two legs are claimed together: if either is a re-import, the whole pair is skipped and
    /// the counts go back to what they were.
    fn reserve_all(&mut self, store: &Store, legs: &[(&str, f64, &str)]) -> Result<bool, String> {
        let snapshot = self.reserved_counts.clone();
        for (day, amount, account) in legs {
            if !self.reserve(store, day, *amount, account)? {
                self.reserved_counts = snapshot;
                return Ok(false);
            }
        }
        Ok(true)
    }

    fn finish(&self, store: &Store, dry_run: bool) -> Result<(), String> {
        if dry_run {
            return Ok(());
        }
        for account in &self.new_accounts {
            store.upsert_account(account, false)?;
        }
        for category in &self.new_categories {
            store.upsert_category(category, false)?;
        }
        for user in &self.new_users {
            store.upsert_user(user)?;
        }
        Ok(())
    }
}

/// `Places · note · location · parent` — the API's `Describe` rule.
fn describe_row(row: &Row) -> String {
    let parts: Vec<&str> = [
        row.payee.as_deref(),
        row.notes.as_deref(),
        row.location.as_deref(),
        row.parent.as_deref(),
    ]
    .into_iter()
    .flatten()
    .map(str::trim)
    .filter(|p| !p.is_empty())
    .collect();
    if parts.is_empty() {
        row.account.trim().to_string()
    } else {
        parts.join(" · ")
    }
}

fn non_empty(value: String) -> Option<String> {
    let trimmed = value.trim().to_string();
    if trimmed.is_empty() {
        None
    } else {
        Some(trimmed)
    }
}

// -------------------------------------------------------- transfer pairing ---

/// Looks for transfer legs that will not pair up, so the user hears about it before the
/// import writes anything.
fn transfer_warnings(data_lines: &[&str], first_line: usize, columns: &[String]) -> Vec<String> {
    let mut leaving: Vec<Leg> = Vec::new();
    let mut arriving: Vec<Leg> = Vec::new();

    for (offset, line) in data_lines.iter().enumerate() {
        if line.trim().is_empty() || looks_like_header(line) {
            continue;
        }
        let line_number = first_line + offset;
        let cells = split_line(line);
        if !cells.iter().any(|cell| transfer_marker(cell).is_some()) {
            continue;
        }
        let cell = |name: &str| column_index(columns, name).and_then(|index| cells.get(index));
        // Only the money column carries the amount; scanning every cell would happily read
        // the time of day (`08:08`) as a number.
        let signed = cell(AMOUNT_COLUMN)
            .and_then(|cell| parse_amount(cell))
            .unwrap_or(0.0);
        let date = cell(DATE_COLUMN)
            .and_then(|cell| parse_date(cell.trim(), ""))
            .map(|(day, _)| day);
        let leg = Leg {
            line: line_number,
            amount: signed.abs(),
            date,
        };
        if signed < 0.0 {
            leaving.push(leg);
        } else {
            arriving.push(leg);
        }
    }

    let mut warnings = Vec::new();
    for out in &leaving {
        if !arriving.iter().any(|i| out.mirrors(i)) {
            warnings.push(format!(
                "line {}: transfer of {} out of an account has no matching incoming leg in this file",
                out.line, out.amount
            ));
        }
    }
    for incoming in &arriving {
        if !leaving.iter().any(|o| incoming.mirrors(o)) {
            warnings.push(format!(
                "line {}: transfer of {} into an account has no matching outgoing leg in this file",
                incoming.line, incoming.amount
            ));
        }
    }
    warnings
}

/// Index of `name` in the normalized header names, if that column exists.
fn column_index(columns: &[String], name: &str) -> Option<usize> {
    columns.iter().position(|column| column == name)
}

/// The identity of a transaction for duplicate detection: value date, amount and account.
///
/// The amount is an `f64`, which is not `Hash`/`Eq`, so it is keyed by its bit pattern. The
/// values always come from the same comparison (`abs(a - b) < 0.005`) so bit equality is the
/// right notion here: two amounts that compare equal in the duplicate check are the same
/// literal in practice, and a near-miss only means one extra row is treated as new.
fn row_key(day: &str, amount: f64, account: &str) -> (String, u64, String) {
    (day.to_string(), amount.to_bits(), account.to_string())
}

struct Leg {
    line: usize,
    amount: f64,
    date: Option<String>,
}

impl Leg {
    /// Same magnitude, and value dates within the window the importer accepts.
    fn mirrors(&self, other: &Leg) -> bool {
        if (self.amount - other.amount).abs() > 0.005 {
            return false;
        }
        match (&self.date, &other.date) {
            (Some(a), Some(b)) => days_between(a, b) <= TRANSFER_PAIR_WINDOW_DAYS,
            _ => true,
        }
    }
}

fn mirrors(out_row: &Row, in_row: &Row) -> bool {
    (out_row.amount.abs() - in_row.amount.abs()).abs() <= 0.005
        && days_between(&out_row.day, &in_row.day) <= TRANSFER_PAIR_WINDOW_DAYS
}

/// Whole days between two ISO dates (`YYYY-MM-DD`); `i64::MAX` when they cannot be parsed.
fn days_between(a: &str, b: &str) -> i64 {
    match (
        crate::api::transaction_day(a),
        crate::api::transaction_day(b),
    ) {
        (Some(x), Some(y)) => (x.to_unix_days() - y.to_unix_days()).abs(),
        _ => i64::MAX,
    }
}

// ------------------------------------------------------------- primitives ---

/// Parses the value date and optional time into `(day, timestamp)`.
///
/// Accepts `YYYY-MM-DD`, `DD.MM.YYYY` and `YYYYMMDD`, because banks write all three; the
/// time column accepts `HH:MM`, `HH:MM:SS` or a bare authorization code (which is not a
/// time and is ignored).
pub fn parse_date(date: &str, time: &str) -> Option<(String, String)> {
    let raw = date.trim();
    let day = if let Some(d) = crate::api::transaction_day(raw) {
        d
    } else if let Some(d) = crate::date::CivilDate::parse_ddmmyyyy(raw) {
        d
    } else if raw.len() == 8 && raw.chars().all(|c| c.is_ascii_digit()) {
        crate::date::CivilDate::new(
            raw[0..4].parse().ok()?,
            raw[4..6].parse().ok()?,
            raw[6..8].parse().ok()?,
        )?
    } else {
        return None;
    };
    let day_text = day.to_iso();
    let clock = parse_time(time);
    Some((day_text.clone(), format!("{day_text}T{clock}")))
}

/// `HH:MM` / `HH:MM:SS`, defaulting to midnight when the column is not a time.
fn parse_time(raw: &str) -> String {
    let trimmed = raw.trim();
    let mut parts = trimmed.split(':');
    let (Some(h), Some(m)) = (parts.next(), parts.next()) else {
        return "00:00:00".to_string();
    };
    if h.len() > 2
        || m.len() > 2
        || !h.chars().all(|c| c.is_ascii_digit())
        || !m.chars().all(|c| c.is_ascii_digit())
    {
        return "00:00:00".to_string();
    }
    let h: u32 = h.parse().unwrap_or(0);
    let m: u32 = m.parse().unwrap_or(0);
    let s: u32 = parts
        .next()
        .filter(|s| s.len() <= 2 && s.chars().all(|c| c.is_ascii_digit()))
        .and_then(|s| s.parse().ok())
        .unwrap_or(0);
    if h > 23 || m > 59 || s > 59 {
        return "00:00:00".to_string();
    }
    format!("{h:02}:{m:02}:{s:02}")
}

/// Very small amount parser: `-149.00`, `1 234,56`, `1.234,56`.
fn parse_amount(cell: &str) -> Option<f64> {
    let trimmed = cell.trim().trim_matches('"').trim();
    if trimmed.is_empty() {
        return None;
    }
    let negative = trimmed.starts_with('-') || (trimmed.starts_with('(') && trimmed.ends_with(')'));
    let sign: String = trimmed
        .chars()
        .filter(|c| c.is_ascii_digit() || *c == '.' || *c == ',' || *c == '-' || *c == '+')
        .collect();
    let cleaned: String = sign
        .chars()
        .filter(|c| *c != '-' && *c != '+')
        .collect::<String>()
        .replace([' ', '\u{a0}'], "");
    if cleaned.is_empty() {
        return None;
    }
    // Decide the decimal separator: the last `.` or `,` wins when both are present.
    let normalized = match (cleaned.rfind('.'), cleaned.rfind(',')) {
        (Some(dot), Some(comma)) if dot > comma => cleaned.replace(',', ""),
        (Some(dot), Some(comma)) if comma > dot => cleaned.replace('.', "").replace(',', "."),
        (None, Some(_)) => cleaned.replace(',', "."),
        _ => cleaned,
    };
    let value: f64 = normalized.parse().ok()?;
    Some(if negative { -value } else { value })
}

/// `Transfer In` / `Transfer Out`, case-insensitive.
fn transfer_marker(cell: &str) -> Option<&'static str> {
    let value = cell.trim();
    if value.eq_ignore_ascii_case(TRANSFER_IN) {
        Some(TRANSFER_IN)
    } else if value.eq_ignore_ascii_case(TRANSFER_OUT) {
        Some(TRANSFER_OUT)
    } else {
        None
    }
}

fn strip_bom(bytes: &[u8]) -> &[u8] {
    bytes.strip_prefix(&[0xEF, 0xBB, 0xBF]).unwrap_or(bytes)
}

fn normalize(value: &str) -> String {
    value
        .trim()
        .trim_matches('"')
        .replace('_', " ")
        .to_lowercase()
}

/// First line within the first 20 that looks like the column header.
fn find_header(lines: &[&str]) -> Option<usize> {
    lines
        .iter()
        .take(20)
        .position(|line| looks_like_header(line))
}

/// A row naming both `date` and `amount`.
fn looks_like_header(line: &str) -> bool {
    let cells = split_line(line);
    if cells.len() < 3 {
        return false;
    }
    let names: Vec<String> = cells.iter().map(|c| normalize(c)).collect();
    names.iter().any(|c| c == "date") && names.iter().any(|c| c == "amount")
}

/// RFC4180-ish splitter (quoted fields, `""` escapes) — same rules as the server's.
pub fn split_line(line: &str) -> Vec<String> {
    let mut cells = Vec::new();
    let mut current = String::new();
    let mut in_quotes = false;
    let mut chars = line.chars().peekable();

    while let Some(ch) = chars.next() {
        if in_quotes {
            if ch == '"' {
                if chars.peek() == Some(&'"') {
                    current.push('"');
                    chars.next();
                } else {
                    in_quotes = false;
                }
            } else {
                current.push(ch);
            }
            continue;
        }
        match ch {
            '"' => in_quotes = true,
            ',' => {
                cells.push(std::mem::take(&mut current));
            }
            _ => current.push(ch),
        }
    }
    cells.push(current);
    cells
}

/// Prints what is about to be imported, including pre-flight warnings.
pub fn describe(doc: &CsvDocument) -> String {
    let mut out = format!(
        "importing {} ({} data row(s), columns: {})",
        doc.path.display(),
        doc.data_rows,
        doc.columns.join(", ")
    );
    for warning in &doc.warnings {
        out.push_str(&format!("\n  warning: {warning}"));
    }
    out
}

/// Human-readable summary of the import.
pub fn render(result: &ImportResult) -> String {
    let mut out = String::new();
    out.push_str(&format!(
        "stored {} transaction(s) locally ({} of them paired transfers), {} skipped as duplicates\n",
        result.imported, result.transfers, result.skipped
    ));

    if !result.errors.is_empty() {
        out.push_str(&format!(
            "\n{} row(s) could not be imported:\n",
            result.errors.len()
        ));
        // A 10k-line export can produce thousands of complaints; show the first ones and
        // say how many were hidden instead of flooding the terminal.
        for error in result.errors.iter().take(20) {
            out.push_str(&format!("  · {error}\n"));
        }
        if result.errors.len() > 20 {
            out.push_str(&format!("  ⋯ {} more\n", result.errors.len() - 20));
        }
    }

    out
}

#[cfg(test)]
mod tests {
    use super::*;

    fn write_temp(name: &str, contents: &[u8]) -> PathBuf {
        let dir = std::env::temp_dir().join("afina-csv-tests");
        std::fs::create_dir_all(&dir).unwrap();
        let path = dir.join(name);
        std::fs::write(&path, contents).unwrap();
        path
    }

    const HEADER: &str = "date,time,account,amount,currency,original amount,original currency,\
category,parent,payee,location,project,notes";

    #[test]
    fn loads_a_valid_export() {
        let path = write_temp(
            "valid.csv",
            format!("{HEADER}\n2026-11-07,17:07,Credit,-149.00,RUB,,,VPN/Internet,,michael,loc,proj,note\n\n2026-11-08,10:00,Cash,-25.00,RUB,,,Food,,jury,loc,proj,note\n").as_bytes(),
        );
        let doc = load(&path).unwrap();
        assert_eq!(doc.data_rows, 2);
        assert!(doc.columns.contains(&"amount".to_string()));
        assert!(doc.text.starts_with("date,time,account"));
    }

    #[test]
    fn imports_plain_rows_and_marks_them_for_sync() {
        let path = write_temp(
            "plain.csv",
            format!("{HEADER}\n2026-11-07,17:07,Credit,-149.00,RUB,,,VPN/Internet,,michael,loc,,note\n2026-11-08,10:00,Cash,25.00,RUB,,,Salary,,anna,loc,,note\n").as_bytes(),
        );
        let doc = load(&path).unwrap();
        let store = Store::open_in_memory().unwrap();
        let result = import(&doc, &store, false).unwrap();
        assert!(result.is_clean(), "{:?}", result.errors);
        assert_eq!(result.imported, 2);

        let txs = store.transactions().unwrap();
        assert_eq!(txs.len(), 2);
        // Expense keeps the bank's sign, income keeps its own; the time ends up in the timestamp.
        let expense = txs.iter().find(|t| t.amount < 0.0).unwrap();
        assert_eq!(expense.date, "2026-11-07T17:07:00");
        assert_eq!(expense.kind, "Expense");
        let income = txs.iter().find(|t| t.amount > 0.0).unwrap();
        assert_eq!(income.kind, "Income");

        // Accounts and categories were created locally, users too.
        assert_eq!(store.accounts().unwrap().len(), 2);
        assert_eq!(store.categories().unwrap().len(), 2);
        assert_eq!(store.users().unwrap().len(), 2);
        // Nothing is synced yet, so a later `--sync` has work to do.
        assert_eq!(store.pending().unwrap().transactions, 2);
        assert_eq!(store.pending().unwrap().accounts, 2);
    }

    #[test]
    fn reimport_skips_duplicates() {
        let path = write_temp(
            "dup.csv",
            format!("{HEADER}\n2026-11-07,17:07,Credit,-149.00,RUB,,,VPN,,m,'',,note\n").as_bytes(),
        );
        let doc = load(&path).unwrap();
        let store = Store::open_in_memory().unwrap();
        assert_eq!(import(&doc, &store, false).unwrap().imported, 1);
        let again = import(&doc, &store, false).unwrap();
        assert_eq!(again.imported, 0);
        assert_eq!(again.skipped, 1);
        assert_eq!(store.transactions().unwrap().len(), 1);
    }

    /// Three identical coffees on one day are three transactions, not one.
    ///
    /// The old check asked "does this account already have a row with this day and amount?"
    /// and answered yes for the second and third rows of the same file.
    #[test]
    fn keeps_rows_that_repeat_within_one_file() {
        let path = write_temp(
            "repeat.csv",
            format!(
                "{HEADER}\n\
                 2026-01-15,11:09,Alpha,-64.99,RUB,,,Food,,alina,,No project,\n\
                 2026-01-15,11:09,Alpha,-64.99,RUB,,,Food,,alina,,No project,\n\
                 2026-01-15,11:09,Alpha,-64.99,RUB,,,Food,,alina,,No project,\n"
            )
            .as_bytes(),
        );
        let doc = load(&path).unwrap();
        let store = Store::open_in_memory().unwrap();
        let result = import(&doc, &store, false).unwrap();

        assert_eq!(result.imported, 3);
        assert_eq!(result.skipped, 0);
        let txs = store.transactions().unwrap();
        assert_eq!(txs.len(), 3);
        let total: f64 = txs.iter().map(|t| t.amount).sum();
        assert!((total - -194.97).abs() < 1e-9, "total was {total}");
    }

    /// Re-importing the same file still adds nothing, and a genuinely extra row still adds one.
    #[test]
    fn a_reimport_adds_only_the_rows_the_database_lacks() {
        let three = format!(
            "{HEADER}\n\
             2026-01-15,11:09,Alpha,-64.99,RUB,,,Food,,alina,,No project,\n\
             2026-01-15,11:09,Alpha,-64.99,RUB,,,Food,,alina,,No project,\n\
             2026-01-15,11:09,Alpha,-64.99,RUB,,,Food,,alina,,No project,\n"
        );
        let path = write_temp("three.csv", three.as_bytes());
        let store = Store::open_in_memory().unwrap();
        let doc = load(&path).unwrap();
        assert_eq!(import(&doc, &store, false).unwrap().imported, 3);

        // Same file again: nothing new.
        let again = import(&doc, &store, false).unwrap();
        assert_eq!(again.imported, 0);
        assert_eq!(again.skipped, 3);

        // A fourth identical row is a real extra transaction.
        let four = write_temp(
            "four.csv",
            format!("{three}2026-01-15,11:09,Alpha,-64.99,RUB,,,Food,,alina,,No project,\n")
                .as_bytes(),
        );
        let doc = load(&four).unwrap();
        let fourth = import(&doc, &store, false).unwrap();
        assert_eq!(fourth.imported, 1);
        assert_eq!(fourth.skipped, 3);
        assert_eq!(store.transactions().unwrap().len(), 4);
    }

    /// Three identical transfers in one file are three transfers.
    ///
    /// The outgoing and incoming legs used to be deduped independently, so after the first
    /// pair was written the remaining legs all looked like re-imports and vanished — the
    /// destination account lost the money with no error reported.
    #[test]
    fn keeps_transfer_pairs_that_repeat_within_one_file() {
        let mut csv = String::from(HEADER);
        csv.push('\n');
        for minute in ["10:00", "10:01", "10:02"] {
            csv.push_str(&format!(
                "2026-01-01,{minute},Black,-200000.00,RUB,,,,,,Transfer Out,No project,\n\
                 2026-01-01,{minute},Alpha,200000.00,RUB,,,,,,Transfer In,No project,\n"
            ));
        }
        let path = write_temp("three-transfers.csv", csv.as_bytes());
        let doc = load(&path).unwrap();
        let store = Store::open_in_memory().unwrap();
        let result = import(&doc, &store, false).unwrap();

        assert_eq!(result.transfers, 3);
        assert_eq!(result.imported, 6);
        let txs = store.transactions().unwrap();
        assert_eq!(txs.len(), 6);
        let alpha: f64 = txs
            .iter()
            .filter(|t| t.amount > 0.0)
            .map(|t| t.amount)
            .sum();
        assert!((alpha - 600000.0).abs() < 1e-9, "alpha got {alpha}");
    }

    /// A transfer leg must not swallow an unrelated plain row of the same amount and day.
    ///
    /// The incoming leg used to be keyed by its negated amount, which collided with the
    /// outgoing leg instead of matching what was actually stored, so a same-day refund of the
    /// same size was skipped and the account came up short.
    #[test]
    fn a_transfer_does_not_hide_a_plain_row_of_the_same_amount() {
        let path = write_temp(
            "refund.csv",
            format!(
                "{HEADER}\n\
                 2026-06-27,07:57,Gaz,6555.00,RUB,,,Shoes,,michael,,Returned the money\n\
                 2026-06-27,07:57,Gaz,-6555.00,RUB,,,Shoes,,michael,,Shoes\n\
                 2026-06-27,07:57,Gaz,-6555.00,RUB,,,,,,Transfer Out,No project,\n\
                 2026-06-27,07:57,Gaz,6555.00,RUB,,,,,,Transfer In,No project,\n"
            )
            .as_bytes(),
        );
        let doc = load(&path).unwrap();
        let store = Store::open_in_memory().unwrap();
        let result = import(&doc, &store, false).unwrap();

        assert_eq!(result.transfers, 1);
        assert_eq!(result.imported, 4);
        assert_eq!(result.skipped, 0);
        let txs = store.transactions().unwrap();
        let total: f64 = txs.iter().map(|t| t.amount).sum();
        assert!(total.abs() < 1e-9, "total was {total}");
    }

    #[test]
    fn dry_run_writes_nothing() {
        let path = write_temp(
            "dry.csv",
            format!("{HEADER}\n2026-11-07,17:07,Credit,-149.00,RUB,,,VPN,,m,loc,,note\n")
                .as_bytes(),
        );
        let doc = load(&path).unwrap();
        let store = Store::open_in_memory().unwrap();
        let result = import(&doc, &store, true).unwrap();
        assert_eq!(result.imported, 1);
        assert!(store.transactions().unwrap().is_empty());
        assert!(store.accounts().unwrap().is_empty());
    }

    #[test]
    fn import_pairs_transfer_legs() {
        let path = write_temp(
            "transfer.csv",
            format!(
                "{HEADER}\n\
                 2026-10-10,22:07,Alpha,950000.00,RUB,,,,,,Transfer In,No project,\n\
                 2026-09-10,22:07,Sber,-950000.00,RUB,,,,,,Transfer Out,No project,\n"
            )
            .as_bytes(),
        );
        let doc = load(&path).unwrap();
        let store = Store::open_in_memory().unwrap();
        let result = import(&doc, &store, false).unwrap();
        assert_eq!(result.transfers, 1);
        assert_eq!(result.imported, 2);

        let txs = store.transactions().unwrap();
        assert_eq!(txs.len(), 2);
        let out = txs.iter().find(|t| t.amount < 0.0).unwrap();
        let into = txs.iter().find(|t| t.amount > 0.0).unwrap();
        assert_eq!(out.kind, "Transfer");
        assert_eq!(
            out.target_account_id.as_deref(),
            txs.iter()
                .find(|t| t.account_id != out.account_id)
                .map(|t| t.account_id.as_str())
        );
        // Legs point at each other.
        assert_eq!(
            into.target_account_id.as_deref(),
            Some(out.account_id.as_str())
        );
    }

    #[test]
    fn unpaired_leg_is_an_error_not_a_half_transfer() {
        let path = write_temp(
            "orphan.csv",
            format!("{HEADER}\n2026-11-01,10:00,Sovok,-500.00,RUB,,,,,,Transfer Out,No project,\n")
                .as_bytes(),
        );
        let doc = load(&path).unwrap();
        let store = Store::open_in_memory().unwrap();
        let result = import(&doc, &store, false).unwrap();
        assert_eq!(result.imported, 0);
        assert_eq!(result.errors.len(), 1);
        assert!(store.transactions().unwrap().is_empty());
    }

    #[test]
    fn parses_dates_and_amounts_in_bank_formats() {
        assert_eq!(
            parse_date("2026-11-07", "17:07").unwrap(),
            ("2026-11-07".to_string(), "2026-11-07T17:07:00".to_string())
        );
        assert_eq!(
            parse_date("07.11.2026", "").unwrap().1,
            "2026-11-07T00:00:00"
        );
        assert_eq!(parse_date("20261107", "").unwrap().0, "2026-11-07");
        // An authorization code is not a time.
        assert_eq!(
            parse_date("2026-11-07", "110576").unwrap().1,
            "2026-11-07T00:00:00"
        );
        assert!(parse_date("garbage", "").is_none());

        assert_eq!(parse_amount("-149.00"), Some(-149.0));
        assert_eq!(parse_amount("1 234,56"), Some(1234.56));
        assert_eq!(parse_amount("1.234,56"), Some(1234.56));
        assert_eq!(parse_amount("1,234.56"), Some(1234.56));
        assert_eq!(parse_amount("(42.00)"), Some(-42.0));
        assert_eq!(parse_amount(""), None);
    }

    #[test]
    fn tolerates_bom_and_crlf() {
        let mut bytes = vec![0xEF, 0xBB, 0xBF];
        bytes.extend_from_slice(
            format!("{HEADER}\r\n2026-11-07,17:07,Credit,-149.00,RUB,,,x,,m,l,p,n\r\n").as_bytes(),
        );
        let path = write_temp("bom.csv", &bytes);
        let doc = load(&path).unwrap();
        assert_eq!(doc.data_rows, 1);
        assert!(!doc.text.starts_with('\u{feff}'));
    }

    #[test]
    fn reports_missing_columns() {
        let path = write_temp("cols.csv", b"date,payee,amount\n2026-11-07,m,149.00\n");
        let err = load(&path).unwrap_err();
        assert!(err.contains("missing required column(s): account"), "{err}");
    }

    #[test]
    fn reports_missing_header() {
        let path = write_temp("nohdr.csv", b"a,b,c\n1,2,3\n");
        let err = load(&path).unwrap_err();
        assert!(err.contains("no header row found"), "{err}");
    }

    #[test]
    fn reports_empty_and_missing_files() {
        let path = write_temp("empty.csv", b"");
        assert!(load(&path).unwrap_err().contains("is empty"));

        let missing = std::env::temp_dir().join("afina-csv-tests/does-not-exist.csv");
        assert!(load(&missing).unwrap_err().contains("cannot read"));
    }

    #[test]
    fn reports_header_without_rows() {
        let path = write_temp("hdr-only.csv", format!("{HEADER}\n\n").as_bytes());
        assert!(load(&path).unwrap_err().contains("no data rows"));
    }

    #[test]
    fn splits_quoted_fields() {
        assert_eq!(split_line(r#"a,"b,c","d""e""#), vec!["a", "b,c", "d\"e"]);
        assert_eq!(split_line("plain,line,here"), vec!["plain", "line", "here"]);
        assert_eq!(split_line("a,,c"), vec!["a", "", "c"]);
    }

    #[test]
    fn skips_repeated_headers_when_counting_rows() {
        let path = write_temp(
            "repeat.csv",
            format!("{HEADER}\n2026-11-07,17:07,Credit,-1,RUB,,,x,,m,l,p,n\n{HEADER}\n2026-11-08,17:07,Credit,-2,RUB,,,x,,m,l,p,n\n").as_bytes(),
        );
        assert_eq!(load(&path).unwrap().data_rows, 2);
    }

    #[test]
    fn amount_is_read_from_the_money_column_not_an_earlier_numeric_cell() {
        let path = write_temp(
            "early-numeric.csv",
            format!(
                "{HEADER}\n\
                 2099,08:08,Alpha,-893.97,RUB,,,,,,Transfer Out,No project,D\n\
                 2099,09:09,Alpha,893.97,RUB,,,,,,Transfer In,No project,D\n"
            )
            .as_bytes(),
        );
        let doc = load(&path).unwrap();
        assert!(doc.warnings.is_empty(), "{:?}", doc.warnings);
    }

    #[test]
    fn no_warning_when_transfer_in_comes_first() {
        let path = write_temp(
            "in-first.csv",
            format!(
                "{HEADER}\n\
                 2026-10-10,22:07,Alpha,950000.00,RUB,,,,,,Transfer In,No project,\n\
                 2026-09-10,22:07,Sber,-950000.00,RUB,,,,,,Transfer Out,No project,\n"
            )
            .as_bytes(),
        );
        let doc = load(&path).unwrap();
        assert!(doc.warnings.is_empty(), "{:?}", doc.warnings);
    }

    #[test]
    fn no_warning_when_transfer_out_comes_first() {
        let path = write_temp(
            "out-first.csv",
            format!(
                "{HEADER}\n\
                 2026-09-10,22:07,Sber,-950000.00,RUB,,,,,,Transfer Out,No project,\n\
                 2026-10-10,22:07,Alpha,950000.00,RUB,,,,,,Transfer In,No project,\n"
            )
            .as_bytes(),
        );
        let doc = load(&path).unwrap();
        assert!(doc.warnings.is_empty(), "{:?}", doc.warnings);
    }

    #[test]
    fn pairs_legs_that_are_not_adjacent() {
        let path = write_temp(
            "far-apart.csv",
            format!(
                "{HEADER}\n\
                 2026-11-03,10:00,Alpha,500.00,RUB,,,,,,Transfer In,No project,\n\
                 2026-11-01,10:00,Credit,-10.00,RUB,,,Food,,x,A,B\n\
                 2026-11-05,10:00,Sber,-500.00,RUB,,,,,,Transfer Out,No project,\n"
            )
            .as_bytes(),
        );
        let doc = load(&path).unwrap();
        let store = Store::open_in_memory().unwrap();
        let result = import(&doc, &store, false).unwrap();
        assert!(result.is_clean(), "{:?}", result.errors);
        assert_eq!(result.transfers, 1);
        assert_eq!(result.imported, 3);
    }

    #[test]
    fn warns_about_an_unpaired_transfer_leg() {
        let path = write_temp(
            "unpaired.csv",
            format!("{HEADER}\n2026-11-01,10:00,Sovok,-500.00,RUB,,,,,,Transfer Out,No project,\n")
                .as_bytes(),
        );
        let doc = load(&path).unwrap();
        assert_eq!(doc.warnings.len(), 1);
        assert!(doc.warnings[0].contains("500"), "{:?}", doc.warnings);
        assert!(describe(&doc).contains("warning:"));
    }

    #[test]
    fn no_warning_when_a_leg_is_mislabelled_but_the_signs_pair() {
        let path = write_temp(
            "mislabelled.csv",
            format!(
                "{HEADER}\n\
                 2026-11-01,10:00,Bar,-1000.00,RUB,,,,,,Transfer In,No project,\n\
                 2026-11-01,10:00,Alpha,1000.00,RUB,,,,,,Transfer In,No project,\n"
            )
            .as_bytes(),
        );
        let doc = load(&path).unwrap();
        assert!(doc.warnings.is_empty(), "{:?}", doc.warnings);
    }

    #[test]
    fn does_not_pair_different_amounts() {
        let path = write_temp(
            "mismatch.csv",
            format!(
                "{HEADER}\n\
                 2026-11-01,10:00,Sovok,-500.00,RUB,,,,,,Transfer Out,No project,\n\
                 2026-11-01,10:00,Gaz,700.00,RUB,,,,,,Transfer In,No project,\n"
            )
            .as_bytes(),
        );
        let doc = load(&path).unwrap();
        assert_eq!(doc.warnings.len(), 2, "{:?}", doc.warnings);
    }

    #[test]
    fn does_not_pair_legs_too_far_apart() {
        let path = write_temp(
            "months-apart.csv",
            format!(
                "{HEADER}\n\
                 2026-11-10,10:00,Alpha,500.00,RUB,,,,,,Transfer In,No project,\n\
                 2026-01-10,10:00,Sber,-500.00,RUB,,,,,,Transfer Out,No project,\n"
            )
            .as_bytes(),
        );
        let doc = load(&path).unwrap();
        assert_eq!(doc.warnings.len(), 2, "{:?}", doc.warnings);
    }

    #[test]
    fn renders_result_with_error_cap() {
        let errors: Vec<String> = (1..=25).map(|i| format!("Line {i}: bad")).collect();
        let result = ImportResult {
            imported: 10,
            skipped: 2,
            transfers: 3,
            errors,
        };
        let text = render(&result);
        assert!(text.contains("stored 10 transaction(s) locally"));
        assert!(text.contains("3 of them paired transfers"));
        assert!(text.contains("2 skipped"));
        assert!(text.contains("⋯ 5 more"));

        let clean = render(&ImportResult {
            imported: 1,
            skipped: 0,
            transfers: 0,
            errors: vec![],
        });
        assert!(!clean.contains("could not be imported"));
    }
}
