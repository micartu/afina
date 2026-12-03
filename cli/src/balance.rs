//! Account balances (`--balance [ACCOUNT]`).
//!
//! A balance is cumulative: opening balance plus the signed amount of **every**
//! transaction on the account, so the period options (`-sd`/`-se`) do not apply. This is
//! the same rule the web, iOS and Android clients use.
//!
//! Transfers are stored as two legs — negative on the source account, positive on the
//! destination — each carrying its own `targetAccountId`, so summing the rows by account
//! already moves the money to the right place.

use std::collections::HashMap;

use crate::api::{Account, Transaction};
use crate::report::money;

const NAME_MIN_WIDTH: usize = 12;
const NAME_MAX_WIDTH: usize = 30;
const RULE: usize = 64;

/// One account and the money currently on it.
#[derive(Debug, Clone)]
pub struct AccountBalance {
    pub name: String,
    /// `Checking` / `Savings` / `Cash` / `CreditCard` / `Investment`.
    pub kind: String,
    pub currency: String,
    /// Opening balance as configured on the account.
    pub initial: f64,
    /// Opening balance + every transaction amount.
    pub balance: f64,
    /// Number of transactions that went into the balance.
    pub count: usize,
}

impl AccountBalance {}

#[derive(Debug, Default)]
pub struct Balances {
    pub rows: Vec<AccountBalance>,
    /// Transactions on accounts the API did not return (counted, never silently dropped).
    pub orphan_transactions: usize,
    pub orphan_total: f64,
}

/// Sums every transaction onto its account, optionally keeping a single account.
///
/// `only` matches the account name: an exact (case-insensitive) match wins, otherwise a
/// unique substring match is accepted. Anything else is an error naming the candidates,
/// so `--balance Cash` never prints the wrong account by accident.
///
/// Accounts whose balance is zero are hidden unless `show_empty` is set (that is what
/// `--show_empty` does). Account selection happens before the empty accounts are dropped,
/// so `--balance Cash --show_empty` still prints a single, possibly empty, account.
pub fn build(
    accounts: &[Account],
    transactions: &[Transaction],
    only: Option<&str>,
    show_empty: bool,
) -> Result<Balances, String> {
    let index: HashMap<&str, usize> = accounts
        .iter()
        .enumerate()
        .map(|(i, a)| (a.id.as_str(), i))
        .collect();

    let mut rows: Vec<AccountBalance> = accounts
        .iter()
        .map(|a| AccountBalance {
            name: a.name.trim().to_string(),
            kind: a.kind.clone(),
            currency: a.currency.clone(),
            initial: a.initial_balance,
            balance: a.initial_balance,
            count: 0,
        })
        .collect();

    let mut balances = Balances::default();
    for tx in transactions {
        match index.get(tx.account_id.as_str()) {
            Some(&i) => {
                rows[i].balance += tx.amount;
                rows[i].count += 1;
            }
            None => {
                balances.orphan_transactions += 1;
                balances.orphan_total += tx.amount;
            }
        }
    }

    // Stable, readable order: by name, then by currency for same-named accounts.
    rows.sort_by(|a, b| {
        a.name
            .to_lowercase()
            .cmp(&b.name.to_lowercase())
            .then_with(|| a.currency.cmp(&b.currency))
    });

    let mut rows = match only.map(str::trim).filter(|q| !q.is_empty()) {
        Some(query) => select(rows, query)?,
        None => rows,
    };
    if !show_empty {
        rows.retain(|r| !is_empty(r.balance));
    }

    balances.rows = rows;
    Ok(balances)
}

/// A balance counts as empty when it rounds to zero at cent precision.
///
/// Amounts are stored as `f64`, so adding thousands of transactions leaves tiny
/// residues (`±1e-10`) on an account that is really empty; comparing them against a
/// bare `0.0` would keep those accounts in the list. A real balance is never smaller
/// than a cent, so cents are the right unit to decide this in.
fn is_empty(balance: f64) -> bool {
    (balance * 100.0).round() == 0.0
}

fn select(rows: Vec<AccountBalance>, query: &str) -> Result<Vec<AccountBalance>, String> {
    let needle = query.to_lowercase();
    let exact: Vec<usize> = rows
        .iter()
        .enumerate()
        .filter(|(_, r)| r.name.to_lowercase() == needle)
        .map(|(i, _)| i)
        .collect();
    let hits = if exact.is_empty() {
        rows.iter()
            .enumerate()
            .filter(|(_, r)| r.name.to_lowercase().contains(&needle))
            .map(|(i, _)| i)
            .collect::<Vec<_>>()
    } else {
        exact
    };

    match hits.len() {
        1 => Ok(vec![rows[hits[0]].clone()]),
        0 if rows.is_empty() => Err(format!(
            "no account matches '{query}' (no accounts are visible to you)"
        )),
        0 => Err(format!(
            "no account matches '{query}'; accounts: {}",
            list_names(&rows)
        )),
        n => Err(format!(
            "'{query}' matches {n} accounts: {}; use a more specific name",
            list_names(&hits.iter().map(|&i| rows[i].clone()).collect::<Vec<_>>())
        )),
    }
}

fn list_names(rows: &[AccountBalance]) -> String {
    let mut names: Vec<String> = rows
        .iter()
        .map(|r| {
            if r.currency.is_empty() {
                r.name.clone()
            } else {
                format!("{} ({})", r.name, r.currency)
            }
        })
        .collect();
    names.sort();
    names.join(", ")
}

// ---------------------------------------------------------------- rendering ---

pub fn render(balances: &Balances) -> String {
    let mut out = String::new();
    out.push_str("Afina  ·  account balances\n");
    out.push_str(&format!(" {}\n", "═".repeat(RULE)));

    if balances.rows.is_empty() {
        out.push_str(
            "\n  No accounts with a non-zero balance (use --show_empty to list every account).\n",
        );
        return out;
    }

    let name_width = balances
        .rows
        .iter()
        .map(|r| r.name.chars().count())
        .max()
        .unwrap_or(NAME_MIN_WIDTH)
        .clamp(NAME_MIN_WIDTH, NAME_MAX_WIDTH);

    out.push_str(&format!(
        "\n  {:<name_width$}  {:<10}  {:>14}  {:>14}  {:>4}\n",
        "ACCOUNT", "TYPE", "INITIAL", "BALANCE", "TX"
    ));
    out.push_str(&format!(" {}\n", "─".repeat(RULE)));
    for row in &balances.rows {
        out.push_str(&format!(
            "  {:<name_width$}  {:<10}  {:>14}  {:>14} {}  {:>4}\n",
            truncate(&row.name, name_width),
            row.kind,
            money(row.initial),
            money(row.balance),
            row.currency,
            row.count
        ));
    }
    out.push_str(&format!(" {}\n", "─".repeat(RULE)));

    for (currency, total, count) in totals(&balances.rows) {
        out.push_str(&format!(
            "  TOTAL  {}  ·  {} {}  ·  {}\n",
            if currency.is_empty() {
                "(no currency)"
            } else {
                &currency
            },
            count,
            if count == 1 { "account" } else { "accounts" },
            money(total)
        ));
    }

    if balances.rows.iter().any(|r| r.initial != 0.0) {
        out.push_str(
            "\n note: balance = opening balance + every transaction on the account \
             (all dates, not just the period).\n",
        );
    }
    if balances.orphan_transactions > 0 {
        out.push_str(&format!(
            "\n note: {} transaction(s) ({}) point at an account that is not visible \
             to you and are not part of any balance.\n",
            balances.orphan_transactions,
            money(balances.orphan_total)
        ));
    }
    out
}

/// Totals per currency — never added across currencies.
fn totals(rows: &[AccountBalance]) -> Vec<(String, f64, usize)> {
    let mut by_currency: HashMap<&str, (f64, usize)> = HashMap::new();
    for row in rows {
        let entry = by_currency.entry(row.currency.as_str()).or_insert((0.0, 0));
        entry.0 += row.balance;
        entry.1 += 1;
    }
    let mut out: Vec<(String, f64, usize)> = by_currency
        .into_iter()
        .map(|(currency, (total, count))| (currency.to_string(), total, count))
        .collect();
    out.sort_by(|a, b| a.0.cmp(&b.0));
    out
}

fn truncate(text: &str, width: usize) -> String {
    let chars: Vec<char> = text.chars().collect();
    if chars.len() <= width {
        return text.to_string();
    }
    let keep = width.saturating_sub(1);
    let mut s: String = chars[..keep].iter().collect();
    s.push('…');
    s
}

#[cfg(test)]
mod tests {
    use super::*;

    fn account(id: &str, name: &str, kind: &str, currency: &str, initial: f64) -> Account {
        Account {
            id: id.into(),
            family_id: "family-1".into(),
            owner_id: "kc".into(),
            name: name.into(),
            kind: kind.into(),
            currency: currency.into(),
            initial_balance: initial,
        }
    }

    fn tx(account: &str, amount: f64, kind: &str, target: Option<&str>) -> Transaction {
        Transaction {
            id: format!("t-{account}-{amount}"),
            owner_id: "kc".into(),
            account_id: account.into(),
            category_id: None,
            amount,
            date: "2026-11-02T00:00:00".into(),
            description: String::new(),
            kind: kind.into(),
            target_account_id: target.map(str::to_string),
            actor_user_id: None,
        }
    }

    fn sample() -> (Vec<Account>, Vec<Transaction>) {
        let accounts = vec![
            account("a1", "Credit", "CreditCard", "EUR", 0.0),
            account("a2", "Checking", "Checking", "EUR", 1250.0),
            account("a3", "Cash", "Cash", "EUR", 120.0),
            account("a4", "Dollars", "Savings", "USD", 10.0),
        ];
        let transactions = vec![
            tx("a1", -500.0, "Expense", None),
            tx("a1", -100.0, "Expense", None),
            tx("a2", 3000.0, "Income", None),
            tx("a2", -200.0, "Transfer", Some("a3")),
            tx("a3", 200.0, "Transfer", None),
        ];
        (accounts, transactions)
    }

    #[test]
    fn balance_is_opening_plus_every_transaction() {
        let (accounts, transactions) = sample();
        let b = build(&accounts, &transactions, None, true).unwrap();
        let get = |name: &str| b.rows.iter().find(|r| r.name == name).unwrap().clone();

        assert_eq!(b.rows.len(), 4);
        assert!((get("Credit").balance - -600.0).abs() < 1e-9);
        assert_eq!(get("Credit").count, 2);
        // Income 3000, transfer leg -200.
        assert!((get("Checking").balance - 4050.0).abs() < 1e-9);
        // Opening 120 + the receiving transfer leg.
        assert!((get("Cash").balance - 320.0).abs() < 1e-9);
        assert!((get("Dollars").balance - 10.0).abs() < 1e-9);

        // Sorted by name.
        let names: Vec<&str> = b.rows.iter().map(|r| r.name.as_str()).collect();
        assert_eq!(names, vec!["Cash", "Checking", "Credit", "Dollars"]);
    }

    #[test]
    fn selects_a_single_account() {
        let (accounts, transactions) = sample();

        // Exact match, any case.
        for query in ["Credit", "credit", " CREDIT "] {
            let b = build(&accounts, &transactions, Some(query), true).unwrap();
            assert_eq!(b.rows.len(), 1, "{query}");
            assert_eq!(b.rows[0].name, "Credit");
        }

        // Unique substring.
        let b = build(&accounts, &transactions, Some("che"), true).unwrap();
        assert_eq!(b.rows[0].name, "Checking");

        // Unknown and ambiguous queries name the candidates instead of guessing.
        let err = build(&accounts, &transactions, Some("Nope"), true).unwrap_err();
        assert!(err.contains("no account matches"), "{err}");
        assert!(err.contains("Credit"), "{err}");

        let err = build(&accounts, &transactions, Some("c"), true).unwrap_err();
        assert!(err.contains("matches 3 accounts"), "{err}");
    }

    #[test]
    fn count_ignores_empty_query() {
        let (accounts, transactions) = sample();
        assert_eq!(
            build(&accounts, &transactions, Some("  "), true)
                .unwrap()
                .rows
                .len(),
            4
        );
    }

    #[test]
    fn counts_transactions_on_unknown_accounts() {
        let (accounts, _) = sample();
        let transactions = vec![tx("gone", -42.0, "Expense", None)];
        let b = build(&accounts, &transactions, None, true).unwrap();
        assert_eq!(b.orphan_transactions, 1);
        assert!((b.orphan_total - -42.0).abs() < 1e-9);
        assert!(render(&b).contains("not visible"));
    }

    #[test]
    fn renders_all_accounts_with_per_currency_totals() {
        let (accounts, transactions) = sample();
        let text = render(&build(&accounts, &transactions, None, true).unwrap());
        assert!(text.contains("account balances"));
        assert!(text.contains("Credit"));
        assert!(text.contains("-600.00"));
        assert!(text.contains("4 050.00"));
        // Currencies are totalled separately, never added together.
        assert!(text.contains("TOTAL  EUR  ·  3 accounts"));
        assert!(text.contains("TOTAL  USD  ·  1 account"));
        assert!(text.contains("opening balance"));
    }

    #[test]
    fn renders_a_single_account() {
        let (accounts, transactions) = sample();
        let text = render(&build(&accounts, &transactions, Some("Cash"), true).unwrap());
        assert!(text.contains("Cash"));
        assert!(!text.contains("Credit"));
        assert!(text.contains("TOTAL  EUR  ·  1 account"));
    }

    #[test]
    fn hides_accounts_with_a_zero_balance_unless_asked() {
        let accounts = vec![
            account("a1", "Credit", "CreditCard", "EUR", 0.0),
            account("a2", "Checking", "Checking", "EUR", 1250.0),
            account("a3", "Empty", "Cash", "EUR", 0.0),
            account("a4", "Settled", "Cash", "EUR", 0.0),
            account("a5", "Cent", "Cash", "EUR", 0.01),
        ];
        let transactions = vec![
            tx("a1", -600.0, "Expense", None),
            // Opening 0 and a +50/-50 pair: the account ends at exactly zero.
            tx("a4", 50.0, "Income", None),
            tx("a4", -50.0, "Expense", None),
        ];

        let hidden = build(&accounts, &transactions, None, false).unwrap();
        let names: Vec<&str> = hidden.rows.iter().map(|r| r.name.as_str()).collect();
        assert_eq!(names, vec!["Cent", "Checking", "Credit"]);
        // The hidden accounts are gone from the totals as well.
        assert!(render(&hidden).contains("TOTAL  EUR  ·  3 accounts"));

        let shown = build(&accounts, &transactions, None, true).unwrap();
        let names: Vec<&str> = shown.rows.iter().map(|r| r.name.as_str()).collect();
        assert_eq!(
            names,
            vec!["Cent", "Checking", "Credit", "Empty", "Settled"],
            "--show_empty lists the zero-balance accounts too"
        );
    }

    #[test]
    fn an_explicitly_named_empty_account_stays_with_show_empty() {
        let accounts = vec![account("a1", "Empty", "Cash", "EUR", 0.0)];

        let hidden = build(&accounts, &[], Some("Empty"), false).unwrap();
        assert!(hidden.rows.is_empty());
        let text = render(&hidden);
        assert!(text.contains("--show_empty"), "{text}");

        let shown = build(&accounts, &[], Some("Empty"), true).unwrap();
        assert_eq!(shown.rows.len(), 1);
        assert_eq!(shown.rows[0].name, "Empty");
        assert!(render(&shown).contains("Empty"));
    }

    #[test]
    fn float_residues_do_not_keep_empty_accounts() {
        // The shape real data has: a balance that is arithmetically zero but carries
        // the f64 residue of thousands of additions, so it is never `== 0.0`.
        let accounts = vec![
            account("a1", "Busy", "Checking", "EUR", 0.0),
            account("a2", "Settled", "Checking", "EUR", 0.0),
        ];
        // 9.9e-11 is the residue an otherwise-empty account had in real data (Sber).
        let transactions = vec![
            tx("a1", 9.906386821967317e-11, "Income", None),
            tx("a2", -1.204898403273091e-10, "Expense", None),
        ];

        let shown = build(&accounts, &transactions, None, true).unwrap();
        assert_ne!(
            shown.rows[0].balance, 0.0,
            "the residue is real, left by f64"
        );

        let hidden = build(&accounts, &transactions, None, false).unwrap();
        assert!(hidden.rows.is_empty(), "a cent-precision zero is hidden");
    }

    #[test]
    fn handles_no_accounts() {
        let b = build(&[], &[], None, true).unwrap();
        assert!(render(&b).contains("No accounts"));
        let err = build(&[], &[], Some("Cash"), true).unwrap_err();
        assert!(err.contains("no accounts are visible"), "{err}");
    }
}
