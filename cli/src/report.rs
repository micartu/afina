//! Period aggregation and the human-readable summary.
//!
//! Layout of the summary:
//!   1. expenses grouped by category (default) or account, biggest spend first;
//!   2. incomes grouped the same way, biggest income first;
//!   3. transfers between own accounts (never income or expense);
//!   4. the net result (income − expenses).
//!
//! The grouping dimension comes from `--group` (`category` by default, `account`,
//! or both).

use std::collections::HashMap;

use crate::api::{transaction_day, Account, Category, Transaction, User};
use crate::date::CivilDate;
use crate::filters::{Exclusions, Filters};

const TREND_WIDTH: usize = 22;
const NAME_MIN_WIDTH: usize = 12;
const NAME_MAX_WIDTH: usize = 32;

/// How rows are grouped in the report.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum GroupBy {
    /// Default: group by transaction category.
    #[default]
    Category,
    Account,
}

impl GroupBy {
    pub fn label(self) -> &'static str {
        match self {
            GroupBy::Category => "category",
            GroupBy::Account => "account",
        }
    }

    pub fn parse(raw: &str) -> Option<Self> {
        let normalized: String = raw
            .trim()
            .trim_start_matches(['~', '='])
            .chars()
            .filter(|c| *c != '-' && *c != '_')
            .flat_map(|c| c.to_lowercase())
            .collect();
        match normalized.as_str() {
            "category" | "categories" | "cat" => Some(GroupBy::Category),
            "account" | "accounts" | "acct" => Some(GroupBy::Account),
            _ => None,
        }
    }
}

#[derive(Debug, Default, Clone)]
pub struct Group {
    /// Group header (`Credit Card`, `Food/Groceries`, `Uncategorised`, …).
    pub name: String,
    /// Total for the group (always positive; the sign comes from the section).
    pub total: f64,
    /// The currency shown next to the total.
    pub currency: String,
    pub count: usize,
    /// Currencies found inside the group; more than one is reported in a footnote.
    pub currencies: Vec<String>,
    /// Individual movements, biggest first.
    pub items: Vec<Item>,
}

#[derive(Debug, Clone)]
pub struct Item {
    pub date: CivilDate,
    pub amount: f64,
    pub label: String,
}

#[derive(Debug)]
pub struct Report {
    pub start: CivilDate,
    pub end: CivilDate,
    pub group_by: GroupBy,
    pub filters: String,
    /// The `--exclude` specs, for the header.
    pub exclusions: String,
    pub expenses: Vec<Group>,
    pub incomes: Vec<Group>,
    pub transfers: Vec<Group>,
    /// Transactions inside the period that were dropped by the filters.
    pub filtered_out: usize,
    /// Transactions inside the period that were dropped by `--exclude`.
    pub excluded: usize,
    /// Transfers whose destination account could not be resolved.
    pub unresolved_links: usize,
    /// When false (the default) the summary is compact: each group is one line with its
    /// total and share. When true it also shows the trend bar and the biggest movements.
    pub verbose: bool,
}

impl Report {
    pub fn expense_total(&self) -> f64 {
        self.expenses.iter().map(|g| g.total).sum()
    }

    pub fn income_total(&self) -> f64 {
        self.incomes.iter().map(|g| g.total).sum()
    }

    pub fn transfer_total(&self) -> f64 {
        self.transfers.iter().map(|g| g.total).sum()
    }

    /// Income − expenses for the period.
    pub fn net(&self) -> f64 {
        self.income_total() - self.expense_total()
    }

    pub fn has_data(&self) -> bool {
        !self.expenses.is_empty() || !self.incomes.is_empty() || !self.transfers.is_empty()
    }

    /// Currencies seen in the report; mixed currencies are reported instead of summed silently.
    pub fn currencies(&self) -> Vec<String> {
        let mut seen: Vec<String> = self
            .expenses
            .iter()
            .chain(self.incomes.iter())
            .chain(self.transfers.iter())
            .flat_map(|g| g.currencies.iter().cloned())
            .collect();
        seen.sort();
        seen.dedup();
        seen
    }
}

// Takes the whole data set plus period, filters, and presentation flags; splitting it
// into a params struct would only add indirection at the single call site.
#[allow(clippy::too_many_arguments)]
pub fn build(
    transactions: &[Transaction],
    accounts: &[Account],
    categories: &[Category],
    users: &[User],
    start: CivilDate,
    end: CivilDate,
    filters: &Filters,
    exclusions: &Exclusions,
    group_by: GroupBy,
    verbose: bool,
) -> Report {
    let account_by_id: HashMap<&str, &Account> =
        accounts.iter().map(|a| (a.id.as_str(), a)).collect();
    let category_by_id: HashMap<&str, &Category> =
        categories.iter().map(|c| (c.id.as_str(), c)).collect();
    let user_by_id: HashMap<&str, &User> = users.iter().map(|u| (u.id.as_str(), u)).collect();

    let mut report = Report {
        start,
        end,
        group_by,
        filters: filters.describe(),
        exclusions: exclusions.describe(),
        expenses: Vec::new(),
        incomes: Vec::new(),
        transfers: Vec::new(),
        filtered_out: 0,
        excluded: 0,
        unresolved_links: 0,
        verbose,
    };

    for tx in transactions {
        let Some(day) = transaction_day(&tx.date) else {
            continue;
        };
        if day < start || day > end {
            continue;
        }
        let account = account_by_id.get(tx.account_id.as_str()).copied();
        let category = tx
            .category_id
            .as_deref()
            .and_then(|id| category_by_id.get(id).copied());
        // The user who made the transaction; `None` when it was not attributed.
        let actor = tx
            .actor_user_id
            .as_deref()
            .and_then(|id| user_by_id.get(id).copied());

        // Excluded rows never reach the totals at all.
        if exclusions.matches(tx, account, category, actor) {
            report.excluded += 1;
            continue;
        }
        if !filters.transaction_matches(tx, account, category, actor) {
            report.filtered_out += 1;
            continue;
        }

        let account_name = account
            .map(|a| a.name.clone())
            .unwrap_or_else(|| format!("Unknown account ({})", short_id(&tx.account_id)));
        let category_name = category
            .map(|c| c.name.trim().to_string())
            .filter(|n| !n.is_empty())
            .unwrap_or_else(|| "(Uncategorised)".to_string());
        let currency = account.map(|a| a.currency.clone()).unwrap_or_default();
        let kind = tx.kind.to_lowercase();
        let magnitude = tx.amount.abs();

        // The API stores positive amounts for income and negative for expenses; fall
        // back to the transaction type when the sign is missing.
        let is_expense =
            kind == "expense" || (kind != "income" && kind != "transfer" && tx.amount < 0.0);
        let is_income =
            kind == "income" || (kind != "expense" && kind != "transfer" && tx.amount > 0.0);

        // The group names the chosen dimension, the item line shows the other one so
        // both views stay informative.
        let (group_name, detail) = match group_by {
            GroupBy::Category => (category_name, account_name),
            GroupBy::Account => (account_name, category_name),
        };
        let label = item_label(&detail, &tx.description);

        if kind == "transfer" {
            let label = match group_by {
                // Transfers are about money movement, so keep the destination visible.
                GroupBy::Account => {
                    transfer_label(tx, &account_by_id, &mut report.unresolved_links)
                }
                GroupBy::Category => {
                    // `→ Target · description`; the source account only adds information
                    // when it differs from the destination.
                    let mut label =
                        transfer_label(tx, &account_by_id, &mut report.unresolved_links);
                    let target = label
                        .strip_prefix("→ ")
                        .unwrap_or(&label)
                        .split(" · ")
                        .next()
                        .unwrap_or("")
                        .trim()
                        .to_string();
                    if !target.is_empty() && !detail.eq_ignore_ascii_case(&target) {
                        label.push_str(" · ");
                        label.push_str(&detail);
                    }
                    label
                }
            };
            add_item(
                &mut report.transfers,
                &group_name,
                currency,
                magnitude,
                day,
                label,
                tx.amount,
            );
        } else if is_expense {
            add_item(
                &mut report.expenses,
                &group_name,
                currency,
                magnitude,
                day,
                label,
                tx.amount,
            );
        } else if is_income {
            add_item(
                &mut report.incomes,
                &group_name,
                currency,
                magnitude,
                day,
                label,
                tx.amount,
            );
        }
    }

    finish(&mut report.expenses);
    finish(&mut report.incomes);
    finish(&mut report.transfers);
    report
}

fn add_item(
    groups: &mut Vec<Group>,
    group_name: &str,
    currency: String,
    magnitude: f64,
    day: CivilDate,
    label: String,
    raw_amount: f64,
) {
    let idx = match groups.iter().position(|g| g.name == group_name) {
        Some(i) => i,
        None => {
            groups.push(Group {
                name: group_name.to_string(),
                ..Default::default()
            });
            groups.len() - 1
        }
    };
    let group = &mut groups[idx];
    group.total += magnitude;
    group.count += 1;
    if group.currency.is_empty() && !currency.is_empty() {
        group.currency = currency.clone();
    }
    if !currency.is_empty() && !group.currencies.contains(&currency) {
        group.currencies.push(currency);
    }
    // Keep the raw sign: for transfers it tells the direction of the movement.
    let amount = if raw_amount == 0.0 {
        magnitude
    } else {
        raw_amount
    };
    group.items.push(Item {
        date: day,
        amount,
        label,
    });
}

fn finish(groups: &mut [Group]) {
    for g in groups.iter_mut() {
        g.currencies.sort();
        g.items.sort_by(|a, b| {
            b.amount
                .abs()
                .partial_cmp(&a.amount.abs())
                .unwrap_or(std::cmp::Ordering::Equal)
                .then_with(|| b.date.cmp(&a.date))
        });
    }
    groups.sort_by(|a, b| {
        b.total
            .partial_cmp(&a.total)
            .unwrap_or(std::cmp::Ordering::Equal)
            .then_with(|| a.name.cmp(&b.name))
    });
}

fn item_label(detail: &str, description: &str) -> String {
    let description = description.trim();
    match description.is_empty() {
        false => format!("{detail} · {description}"),
        true => detail.to_string(),
    }
}

fn transfer_label(
    tx: &Transaction,
    accounts: &HashMap<&str, &Account>,
    unresolved: &mut usize,
) -> String {
    let target = tx
        .target_account_id
        .as_deref()
        .and_then(|id| accounts.get(id).copied())
        .map(|a| a.name.clone());
    let target = match target {
        Some(name) => name,
        None => {
            *unresolved += 1;
            match tx.target_account_id.as_deref() {
                Some(id) => format!("unknown account ({})", short_id(id)),
                None => "no target".to_string(),
            }
        }
    };
    let mut label = format!("→ {target}");
    let description = tx.description.trim();
    if !description.is_empty() {
        label.push_str(" · ");
        label.push_str(description);
    }
    label
}

fn short_id(id: &str) -> String {
    id.chars().take(8).collect()
}

// ---------------------------------------------------------------- rendering ---

pub fn render(report: &Report) -> String {
    let mut out = String::new();
    out.push_str(&header(report));

    if !report.has_data() {
        out.push_str("\n  No transactions in this period");
        if !report.filters.is_empty() {
            out.push_str(" match the given filters");
        }
        out.push_str(".\n");
        return out;
    }

    // One width for every row so the columns line up; long names are shortened.
    let name_width = group_name_width(report);

    let expense_total = report.expense_total();
    let max_group = report
        .expenses
        .iter()
        .chain(report.incomes.iter())
        .map(|g| g.total)
        .fold(0.0_f64, f64::max);

    if !report.expenses.is_empty() {
        out.push_str(&format!(
            "\n EXPENSES  ·  by {}  ·  {}\n",
            report.group_by.label(),
            summary_line(
                report.expenses.len(),
                report.group_by,
                expense_total,
                &report.expenses
            )
        ));
        out.push_str(&format!(" {}\n", "─".repeat(64)));
        for (rank, group) in report.expenses.iter().enumerate() {
            out.push_str(&render_group(
                group,
                rank + 1,
                name_width,
                expense_total,
                max_group,
                report.verbose,
            ));
        }
        out.push_str(&format!(
            "  {:name_width$} {:>14}\n",
            "TOTAL",
            money(expense_total)
        ));
    }

    if !report.incomes.is_empty() {
        out.push_str(&format!(
            "\n INCOMES  ·  by {}  ·  {}\n",
            report.group_by.label(),
            summary_line(
                report.incomes.len(),
                report.group_by,
                report.income_total(),
                &report.incomes
            )
        ));
        out.push_str(&format!(" {}\n", "─".repeat(64)));
        for (rank, group) in report.incomes.iter().enumerate() {
            out.push_str(&render_group(
                group,
                rank + 1,
                name_width,
                report.income_total(),
                max_group,
                report.verbose,
            ));
        }
    }

    if !report.transfers.is_empty() {
        out.push_str(&format!(
            "\n TRANSFERS  ·  by {}  ·  between own accounts, not income or expense\n",
            report.group_by.label()
        ));
        out.push_str(&format!(" {}\n", "─".repeat(64)));
        for (rank, group) in report.transfers.iter().enumerate() {
            out.push_str(&render_group(
                group,
                rank + 1,
                name_width,
                report.transfer_total(),
                max_group,
                report.verbose,
            ));
        }
    }

    out.push_str(&footer(report));
    out
}

/// Width used for the group-name column, shared by all sections.
fn group_name_width(report: &Report) -> usize {
    let longest = report
        .expenses
        .iter()
        .chain(report.incomes.iter())
        .chain(report.transfers.iter())
        .map(|g| g.name.chars().count())
        .max()
        .unwrap_or(NAME_MIN_WIDTH);
    longest.clamp(NAME_MIN_WIDTH, NAME_MAX_WIDTH)
}

fn header(report: &Report) -> String {
    let mut out = String::new();
    out.push_str(&format!(
        "Afina  ·  {} – {}\n",
        report.start.to_ddmmyyyy(),
        report.end.to_ddmmyyyy()
    ));
    out.push_str(&format!(" {}\n", "═".repeat(64)));
    out.push_str(&format!(
        " Filter: {}\n",
        if report.filters.is_empty() {
            "none (all accounts & categories)"
        } else {
            &report.filters
        }
    ));
    if !report.exclusions.is_empty() {
        out.push_str(&format!(" Exclude: {}\n", report.exclusions));
    }
    if report.filtered_out > 0 {
        out.push_str(&format!(
            " {} transaction(s) hidden by the filters\n",
            report.filtered_out
        ));
    }
    if report.excluded > 0 {
        out.push_str(&format!(
            " {} transaction(s) hidden by --exclude\n",
            report.excluded
        ));
    }
    out
}

fn render_group(
    group: &Group,
    rank: usize,
    name_width: usize,
    section_total: f64,
    max_group: f64,
    verbose: bool,
) -> String {
    let mut out = String::new();
    let share = if section_total > 0.0 {
        group.total / section_total * 100.0
    } else {
        0.0
    };

    // Compact (default): one line per group — rank, name, total, share. No trend bar and
    // no per-item breakdown, so the whole summary fits on a screen.
    if !verbose {
        out.push_str(&format!(
            "{:>3}. {:name_width$} {:>14}  {:>5.1}%
",
            rank,
            truncate(&group.name, name_width),
            money(group.total),
            share,
        ));
        return out;
    }
    // Linear for small numbers; compressed for large ones so one dominant group
    // does not squeeze everything else into a single block.
    let share_of_max = if max_group > 0.0 {
        group.total / max_group
    } else {
        0.0
    };
    let scaled = (share_of_max * 3.0).min(1.0).sqrt() / 3.0_f64.sqrt();
    let bar_len = if group.total <= 0.0 {
        0
    } else {
        ((scaled * TREND_WIDTH as f64).round() as usize).clamp(1, TREND_WIDTH)
    };
    let name = truncate(&group.name, name_width);

    out.push_str(&format!(
        "{:>3}. {:name_width$} {:>14}  {:>5.1}%  {} {}  {:>3} tx\n",
        rank,
        name,
        money(group.total),
        share,
        "█".repeat(bar_len),
        " ".repeat(TREND_WIDTH.saturating_sub(bar_len)),
        group.count,
    ));

    let top = group.items.len().min(3);
    for item in &group.items[..top] {
        out.push_str(&format!(
            "     {} {}  {}\n",
            item.date.to_ddmmyyyy(),
            money(item.amount.abs()),
            truncate(&item.label, 34)
        ));
    }
    let hidden = group.items.len().saturating_sub(top);
    if hidden > 0 {
        out.push_str(&format!("     ⋯ {} more\n", hidden));
    }
    out
}

fn footer(report: &Report) -> String {
    let mut out = String::new();
    out.push_str(&format!(" {}\n", "═".repeat(64)));
    out.push_str(&format!(
        " Income:   {:>14}\n Expenses: {:>14}\n",
        money(report.income_total()),
        money(report.expense_total())
    ));

    let net = report.net();
    let verdict = if nearly_zero(net) {
        "you broke even".to_string()
    } else if net > 0.0 {
        format!("you earned {}", money(net.abs()))
    } else {
        format!("you lost {}", money(net.abs()))
    };
    out.push_str(&format!(" NET:      {:>14}  ({verdict})\n", money(net)));

    let currencies = report.currencies();
    if currencies.len() > 1 {
        out.push_str(&format!(
            "\n note: totals mix {} currencies ({}); figures are added up as-is.\n",
            currencies.len(),
            currencies.join(", ")
        ));
    }

    let mixed_groups = report
        .expenses
        .iter()
        .chain(report.incomes.iter())
        .chain(report.transfers.iter())
        .filter(|g| g.currencies.len() > 1)
        .count();
    if mixed_groups > 0 {
        out.push_str(&format!(
            "\n note: {mixed_groups} {} hold more than one currency; each total adds them up as-is.\n",
            if mixed_groups == 1 {
                "group does"
            } else {
                "groups do"
            }
        ));
    }

    if report.unresolved_links > 0 {
        out.push_str(&format!(
            "\n note: {} transfer(s) point at an account that is not visible to you.\n",
            report.unresolved_links
        ));
    }

    if report.group_by == GroupBy::Category && has_uncategorised(&report.expenses) {
        out.push_str(
            "\n hint: (Uncategorised) groups transactions without a category; \
             `--group:account` shows them per account.\n",
        );
    }
    out
}

fn has_uncategorised(groups: &[Group]) -> bool {
    groups.iter().any(|g| g.name.starts_with("(Uncategorised"))
}

/// `3 categories · 1 575.50 EUR` (pluralised, currency only when unambiguous).
fn summary_line(groups: usize, group_by: GroupBy, total: f64, detail: &[Group]) -> String {
    let mut codes: Vec<&str> = detail
        .iter()
        .flat_map(|g| g.currencies.iter().map(|c| c.as_str()))
        .collect();
    codes.sort();
    codes.dedup();
    let currency = if codes.is_empty() {
        String::new()
    } else if codes.len() == 1 {
        codes[0].to_string()
    } else {
        format!("({} currencies)", codes.len())
    };
    format!(
        "{groups} {}  ·  {} {}",
        match (group_by, groups) {
            (GroupBy::Category, 1) => "category",
            (GroupBy::Category, _) => "categories",
            (GroupBy::Account, 1) => "account",
            (GroupBy::Account, _) => "accounts",
        },
        money(total),
        currency
    )
    .trim_end()
    .to_string()
}

fn nearly_zero(v: f64) -> bool {
    v.abs() < 0.005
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

/// Formats an amount with thin, fixed grouping: `1234567.891` → `1 234 567.89`.
pub fn money(value: f64) -> String {
    let negative = value < -0.005;
    let abs = value.abs();
    let cents = (abs * 100.0).round() as i128;
    let whole = cents / 100;
    let frac = (cents % 100) as u32;

    let digits = whole.to_string();
    let mut grouped = String::new();
    for (i, ch) in digits.chars().enumerate() {
        if i > 0 && (digits.len() - i).is_multiple_of(3) {
            grouped.push(' ');
        }
        grouped.push(ch);
    }
    let body = format!("{grouped}.{frac:02}");
    if negative {
        format!("-{body}")
    } else {
        body
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn account(id: &str, name: &str, kind: &str) -> Account {
        Account {
            id: id.into(),
            family_id: "family-1".into(),
            owner_id: "kc-subject".into(),
            name: name.into(),
            kind: kind.into(),
            currency: "EUR".into(),
            initial_balance: 0.0,
        }
    }

    fn category(id: &str, name: &str) -> Category {
        Category {
            id: id.into(),
            owner_id: "kc-subject".into(),
            name: name.into(),
            kind: "Expense".into(),
            hex_color: "#64748b".into(),
        }
    }

    fn tx(
        account: &str,
        amount: f64,
        kind: &str,
        date: &str,
        description: &str,
        category: Option<&str>,
    ) -> Transaction {
        Transaction {
            id: format!("id-{account}-{date}-{amount}"),
            owner_id: "kc-subject".into(),
            account_id: account.into(),
            category_id: category.map(str::to_string),
            amount,
            date: format!("{date}T00:00:00"),
            description: description.into(),
            kind: kind.into(),
            target_account_id: None,
            actor_user_id: None,
        }
    }

    fn user(id: &str, name: &str) -> User {
        User {
            id: id.into(),
            family_id: "family-1".into(),
            email: format!("{}@example.com", name.to_lowercase()),
            display_name: name.into(),
        }
    }

    fn sample() -> (Vec<Transaction>, Vec<Account>, Vec<Category>, Vec<User>) {
        let accounts = vec![
            account("a1", "Credit Card", "CreditCard"),
            account("a2", "Checking", "Checking"),
            account("a3", "Cash", "Cash"),
        ];
        let categories = vec![
            category("c1", "Food/Groceries"),
            category("c2", "Salary"),
            category("c3", "Electronics"),
        ];
        let mut transactions = vec![
            tx("a1", -500.0, "Expense", "2026-11-02", "laptop", Some("c3")),
            tx("a1", -100.0, "Expense", "2026-11-03", "monitor", Some("c3")),
            tx("a2", -50.0, "Expense", "2026-11-04", "market", Some("c1")),
            tx("a3", -25.0, "Expense", "2026-11-05", "coffee", None),
            tx("a2", 3000.0, "Income", "2026-11-01", "november", Some("c2")),
            tx("a3", 100.0, "Income", "2026-11-06", "gift", None),
            // Outside the period
            tx("a2", -999.0, "Expense", "2026-10-31", "old", Some("c1")),
        ];
        // Two of the rows are attributed to a family member.
        transactions[0].actor_user_id = Some("u-anna".into());
        transactions[2].actor_user_id = Some("u-olga".into());
        let mut transfer = tx("a2", -200.0, "Transfer", "2026-11-07", "to cash", None);
        transfer.target_account_id = Some("a3".into());
        transactions.push(transfer);
        let users = vec![user("u-anna", "Anna"), user("u-olga", "Olga")];
        (transactions, accounts, categories, users)
    }

    fn build_with(filters: &Filters, group_by: GroupBy) -> Report {
        build_verbose(filters, group_by, false)
    }

    fn build_verbose(filters: &Filters, group_by: GroupBy, verbose: bool) -> Report {
        build_with_exclusions(filters, &Exclusions::default(), group_by, verbose)
    }

    #[allow(clippy::too_many_arguments)]
    fn build_with_exclusions(
        filters: &Filters,
        exclusions: &Exclusions,
        group_by: GroupBy,
        verbose: bool,
    ) -> Report {
        let (t, a, c, u) = sample();
        build(
            &t,
            &a,
            &c,
            &u,
            CivilDate::new(2026, 11, 1).unwrap(),
            CivilDate::new(2026, 11, 30).unwrap(),
            filters,
            exclusions,
            group_by,
            verbose,
        )
    }

    fn build_sample(filters: &Filters) -> Report {
        build_with(filters, GroupBy::Category)
    }

    #[test]
    fn groups_expenses_by_category_by_default() {
        let r = build_sample(&Filters::default());
        assert_eq!(r.group_by, GroupBy::Category);
        let names: Vec<&str> = r.expenses.iter().map(|g| g.name.as_str()).collect();
        assert_eq!(
            names,
            vec!["Electronics", "Food/Groceries", "(Uncategorised)"]
        );
        assert!((r.expenses[0].total - 600.0).abs() < 1e-9);
        assert_eq!(r.expenses[0].count, 2);
        // Item lines name the account so the information is not lost.
        assert_eq!(r.expenses[0].items[0].label, "Credit Card · laptop");
        assert!((r.income_total() - 3100.0).abs() < 1e-9);
        assert!((r.expense_total() - 675.0).abs() < 1e-9);
        assert!((r.net() - 2425.0).abs() < 1e-9);
    }

    #[test]
    fn groups_by_account_on_request() {
        let r = build_with(&Filters::default(), GroupBy::Account);
        let names: Vec<&str> = r.expenses.iter().map(|g| g.name.as_str()).collect();
        assert_eq!(names, vec!["Credit Card", "Checking", "Cash"]);
        assert!((r.expenses[0].total - 600.0).abs() < 1e-9);
        assert_eq!(r.expenses[0].items[0].label, "Electronics · laptop");
        assert_eq!(r.transfers[0].items[0].label, "→ Cash · to cash");
    }

    #[test]
    fn incomes_are_grouped_as_well() {
        let r = build_sample(&Filters::default());
        let names: Vec<&str> = r.incomes.iter().map(|g| g.name.as_str()).collect();
        assert_eq!(names, vec!["Salary", "(Uncategorised)"]);
        assert!((r.incomes[0].total - 3000.0).abs() < 1e-9);
        assert_eq!(r.incomes[0].items[0].label, "Checking · november");
    }

    #[test]
    fn uncategorised_group_is_shared_by_expenses_and_incomes() {
        let r = build_sample(&Filters::default());
        let expense_uncat = r
            .expenses
            .iter()
            .find(|g| g.name == "(Uncategorised)")
            .unwrap();
        assert!((expense_uncat.total - 25.0).abs() < 1e-9);
        let income_uncat = r
            .incomes
            .iter()
            .find(|g| g.name == "(Uncategorised)")
            .unwrap();
        assert!((income_uncat.total - 100.0).abs() < 1e-9);
    }

    #[test]
    fn filters_are_combined_with_and() {
        let mut f = Filters::default();
        f.add_spec("account=Credit Card").unwrap();
        let r = build_sample(&f);
        assert_eq!(r.expenses.len(), 1);
        assert!(r.incomes.is_empty());
        assert_eq!(r.expenses[0].name, "Electronics");

        let mut f = Filters::default();
        f.add_spec("account=~card").unwrap();
        f.add_spec("account-type=CreditCard").unwrap();
        let r = build_sample(&f);
        assert_eq!(r.expenses.len(), 1);

        let mut f = Filters::default();
        f.add_spec("account=~credit").unwrap();
        f.add_spec("category=~Salary").unwrap();
        let r = build_sample(&f);
        // No transaction is both on the credit card and in Salary.
        assert!(!r.has_data());
    }

    #[test]
    fn user_filter_selects_attributed_rows() {
        let mut f = Filters::default();
        f.add_spec("user=Anna").unwrap();
        let r = build_sample(&f);
        // Only the laptop expense is attributed to Anna.
        assert_eq!(r.expenses.len(), 1);
        assert!((r.expense_total() - 500.0).abs() < 1e-9);
        assert!(r.incomes.is_empty());
        assert!(r.transfers.is_empty());
        // Unattributed rows are hidden, and counted as such.
        assert_eq!(r.filtered_out, 6);
        assert!(render(&r).contains("Filter: user=Anna"));

        // The e-mail and the id resolve to the same person.
        for spec in ["user=anna@example.com", "user=u-anna"] {
            let mut f = Filters::default();
            f.add_spec(spec).unwrap();
            assert_eq!(build_sample(&f).expense_total(), 500.0);
        }

        // Someone who never appears in the period leaves an empty report.
        let mut f = Filters::default();
        f.add_spec("user=Nobody").unwrap();
        assert!(!build_sample(&f).has_data());
    }

    #[test]
    fn category_filter_matches_hierarchy() {
        let mut f = Filters::default();
        f.add_spec("category=~Food").unwrap();
        let r = build_sample(&f);
        assert_eq!(r.expense_total(), 50.0);
        assert_eq!(r.expenses[0].name, "Food/Groceries");
    }

    #[test]
    fn parses_group_values() {
        assert_eq!(GroupBy::parse("category"), Some(GroupBy::Category));
        assert_eq!(GroupBy::parse("~category"), Some(GroupBy::Category));
        assert_eq!(GroupBy::parse("Categories"), Some(GroupBy::Category));
        assert_eq!(GroupBy::parse("account"), Some(GroupBy::Account));
        assert_eq!(GroupBy::parse("ACCOUNT"), Some(GroupBy::Account));
        assert_eq!(GroupBy::parse("acct"), Some(GroupBy::Account));
        assert_eq!(GroupBy::parse("banana"), None);
    }

    #[test]
    fn renders_and_reports_loss() {
        let (mut t, a, c, u) = sample();
        t.push(tx("a2", -5000.0, "Expense", "2026-11-08", "rent", None));
        let r = build(
            &t,
            &a,
            &c,
            &u,
            CivilDate::new(2026, 11, 1).unwrap(),
            CivilDate::new(2026, 11, 30).unwrap(),
            &Filters::default(),
            &Exclusions::default(),
            GroupBy::Category,
            false,
        );
        assert!(r.net() < 0.0);
        let text = render(&r);
        assert!(text.contains("EXPENSES"));
        assert!(text.contains("INCOMES"));
        assert!(text.contains("by category"));
        assert!(text.contains("you lost"));
        assert!(text.contains("NET:"));
        // The uncategorised group (rent + coffee) is the biggest expense now.
        assert!(text.find("(Uncategorised)").unwrap() < text.find("Electronics").unwrap());
    }

    #[test]
    fn compact_summary_is_one_line_per_group_without_items() {
        // Default (not verbose): category, total and share only — no trend bar, no item lines.
        let r = build_verbose(&Filters::default(), GroupBy::Category, false);
        let text = render(&r);
        assert!(text.contains("Electronics"));
        assert!(text.contains('%'));
        // The per-item breakdown ("Credit Card · laptop") must not appear.
        assert!(!text.contains("Credit Card · laptop"));
        // Nor the trend bar glyphs.
        assert!(!text.contains('█'));
        // Nor the "N more" overflow marker.
        assert!(!text.contains("more\n"));
    }

    #[test]
    fn verbose_summary_shows_items_and_trend_bar() {
        let r = build_verbose(&Filters::default(), GroupBy::Category, true);
        let text = render(&r);
        assert!(text.contains("Credit Card · laptop"));
        assert!(text.contains('█'));
    }

    #[test]
    fn renders_by_account_on_request() {
        let r = build_with(&Filters::default(), GroupBy::Account);
        let text = render(&r);
        assert!(text.contains("by account"));
        assert!(text.contains("3 accounts"));
        assert!(!text.contains("by category"));
    }

    #[test]
    fn empty_period_renders_notice() {
        let (t, a, c, u) = sample();
        let r = build(
            &t,
            &a,
            &c,
            &u,
            CivilDate::new(2025, 1, 1).unwrap(),
            CivilDate::new(2025, 1, 31).unwrap(),
            &Filters::default(),
            &Exclusions::default(),
            GroupBy::Category,
            false,
        );
        assert!(render(&r).contains("No transactions in this period"));
    }

    #[test]
    fn exclusions_drop_rows_from_the_totals() {
        // Excluding the Credit Card account removes the laptop and monitor expenses.
        let mut e = Exclusions::default();
        e.add_spec("account=Credit Card").unwrap();
        let r = build_with_exclusions(&Filters::default(), &e, GroupBy::Category, false);
        assert_eq!(r.excluded, 2);
        assert!(!r.expenses.iter().any(|g| g.name == "Electronics"));
        assert!((r.expense_total() - 75.0).abs() < 1e-9);

        // Excluding a user drops the attributed rows.
        let mut e = Exclusions::default();
        e.add_spec("user=Anna").unwrap();
        let r = build_with_exclusions(&Filters::default(), &e, GroupBy::Category, false);
        assert_eq!(r.excluded, 1);

        // Excluding a category subtree hides Food/Groceries but keeps the rest.
        let mut e = Exclusions::default();
        e.add_spec("category=~Food").unwrap();
        let r = build_with_exclusions(&Filters::default(), &e, GroupBy::Category, false);
        assert_eq!(r.excluded, 1);
        assert!(!r.expenses.iter().any(|g| g.name == "Food/Groceries"));

        // Exclusions combine with filters and are reported in the header. The Cash
        // account holds the coffee expense and the gift income, and exclusions run
        // before filters, so both rows are excluded even though only one is an expense.
        let mut f = Filters::default();
        f.add_spec("type=Expense").unwrap();
        let mut e = Exclusions::default();
        e.add_spec("account=Cash").unwrap();
        let r = build_with_exclusions(&f, &e, GroupBy::Category, false);
        assert_eq!(r.excluded, 2);
        let text = render(&r);
        assert!(text.contains("2 transaction(s) hidden by --exclude"));
        // The excluded specs are visible in the header.
        assert!(text.contains("Exclude: account=Cash"));
    }

    #[test]
    fn formats_money() {
        assert_eq!(money(0.0), "0.00");
        assert_eq!(money(1234567.891), "1 234 567.89");
        assert_eq!(money(-42.5), "-42.50");
        assert_eq!(money(999.994), "999.99");
    }

    #[test]
    fn truncates_long_names() {
        assert_eq!(truncate("short", 10), "short");
        assert_eq!(truncate("abcdefghijk", 5), "abcd…");
    }
}
