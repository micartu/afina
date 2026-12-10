//! `--filter key=value` / `--filter key=~value` handling.
//!
//! Every filter given on the command line must match: filters are combined with AND.
//! Within a single filter, `~` means "contains" (case-insensitive) and the plain form
//! means "equals exactly" (case-insensitive).

use crate::api::{Account, Category, Transaction, User};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Field {
    Account,
    AccountType,
    Category,
    Description,
    TransactionType,
    Currency,
    Id,
    /// The family member a transaction is attributed to (`actorUserId`).
    User,
}

impl Field {
    pub fn parse(raw: &str) -> Option<Self> {
        let normalized: String = raw
            .chars()
            .filter(|c| *c != '-' && *c != '_')
            .flat_map(|c| c.to_lowercase())
            .collect();
        Some(match normalized.as_str() {
            "account" | "accounts" | "acct" => Field::Account,
            "accounttype" | "acctype" => Field::AccountType,
            "category" | "categories" | "cat" => Field::Category,
            "description" | "desc" | "note" => Field::Description,
            "type" | "kind" => Field::TransactionType,
            "currency" | "cur" => Field::Currency,
            "id" | "transactionid" => Field::Id,
            "user" | "users" | "actor" | "actoruser" | "actoruserid" | "madeby" | "by" | "who" => {
                Field::User
            }
            _ => return None,
        })
    }

    pub fn name(self) -> &'static str {
        match self {
            Field::Account => "account",
            Field::AccountType => "account-type",
            Field::Category => "category",
            Field::Description => "description",
            Field::TransactionType => "type",
            Field::Currency => "currency",
            Field::Id => "id",
            Field::User => "user",
        }
    }
}

#[derive(Debug, Clone)]
pub struct Filter {
    pub field: Field,
    /// `true` for `~value` (contains), `false` for an exact match.
    pub contains: bool,
    pub value: String,
    /// Lower-cased `value`, pre-computed for comparisons.
    needle: String,
}

impl Filter {
    pub fn describe(&self) -> String {
        format!(
            "{}{}{}",
            self.field.name(),
            if self.contains { "~" } else { "=" },
            self.value
        )
    }

    pub fn matches_text(&self, haystack: &str) -> bool {
        let hay = haystack.to_lowercase();
        if self.contains {
            hay.contains(&self.needle)
        } else {
            hay == self.needle
        }
    }
}

#[derive(Debug, Default, Clone)]
pub struct Filters {
    pub items: Vec<Filter>,
}

impl Filters {
    /// Parses one `key=value` / `key=~value` spec.
    pub fn add_spec(&mut self, spec: &str) -> Result<(), String> {
        let spec = spec.trim();
        let (field_raw, rest) = spec
            .split_once('=')
            .ok_or_else(|| format!("invalid filter '{spec}'; expected key=value or key=~value"))?;
        let field = Field::parse(field_raw.trim()).ok_or_else(|| {
            format!(
                "unknown filter key '{}'; use one of: account, account-type, category, \
                 description, type, currency, id, user",
                field_raw.trim()
            )
        })?;

        // `=` was consumed above; a leading `~` on the value now means "contains".
        let (contains, value) = match rest.strip_prefix('~') {
            Some(v) => (true, v),
            None => (false, rest),
        };
        if value.trim().is_empty() {
            return Err(format!("filter '{}' has an empty value", field.name()));
        }

        self.items.push(Filter {
            field,
            contains,
            value: value.to_string(),
            needle: value.to_lowercase(),
        });
        Ok(())
    }

    /// Also used by the renderer to decide whether to mention the filters at all.
    #[allow(dead_code)]
    pub fn is_empty(&self) -> bool {
        self.items.is_empty()
    }

    /// True when at least one filter uses `field` (e.g. to fetch data only when needed).
    pub fn uses(&self, field: Field) -> bool {
        self.items.iter().any(|f| f.field == field)
    }

    pub fn describe(&self) -> String {
        self.items
            .iter()
            .map(Filter::describe)
            .collect::<Vec<_>>()
            .join(" AND ")
    }

    /// Transactions matching every filter. A filter on a field the transaction cannot
    /// provide (e.g. category for an uncategorised transfer) fails, so AND stays honest.
    pub fn transaction_matches(
        &self,
        tx: &Transaction,
        account: Option<&Account>,
        category: Option<&Category>,
        actor: Option<&User>,
    ) -> bool {
        self.items.iter().all(|f| {
            match f.field {
                Field::Account => account.map(|a| f.matches_text(&a.name)).unwrap_or_else(|| {
                    // Fall back to the raw id so a filter on an unknown account still works.
                    f.matches_text(&tx.account_id)
                }),
                Field::AccountType => account.map(|a| f.matches_text(&a.kind)).unwrap_or(false),
                Field::Currency => account
                    .map(|a| f.matches_text(&a.currency))
                    .unwrap_or(false),
                Field::Category => category
                    .map(|c| category_matches(f, &c.name))
                    .unwrap_or(false),
                Field::Description => f.matches_text(&tx.description),
                Field::TransactionType => f.matches_text(&tx.kind),
                Field::Id => f.matches_text(&tx.id),
                // An unattributed row never matches a user filter (AND stays honest);
                // when the user is unknown, fall back to the raw id.
                Field::User => match tx.actor_user_id.as_deref() {
                    None => false,
                    Some(id) => match actor {
                        Some(u) if u.id == id => user_matches(f, u),
                        _ => f.matches_text(id),
                    },
                },
            }
        })
    }
}

/// `--exclude key=value`: rows matching ANY exclusion are dropped from the report
/// before anything is calculated. Only `account`, `category` and `user` may be
/// excluded; the value matches like a filter value (exact, or `~value` for contains).
#[derive(Debug, Default, Clone)]
pub struct Exclusions {
    pub items: Vec<Filter>,
}

impl Exclusions {
    /// The only dimensions that can be excluded.
    const ALLOWED: [Field; 3] = [Field::Account, Field::Category, Field::User];

    /// Parses a whole `--exclude` argument. A token carrying `=` starts a key; a bare
    /// token adds another value to the previous key, so
    /// `account=Credit Cash Checking user=Anna` excludes all three accounts and Anna
    /// (values may also be comma-separated: `account=Credit,Cash`). Everything
    /// mentioned is excluded — the resulting filters are OR-ed.
    pub fn add_specs(&mut self, raw: &str) -> Result<(), String> {
        let mut pending: Option<(Field, bool, Vec<String>)> = None;
        for token in raw.split_whitespace() {
            if let Some((key, value)) = token.split_once('=') {
                if let Some(done) = pending.take() {
                    self.push_values(done);
                }
                let field = Field::parse(key.trim()).ok_or_else(|| {
                    format!(
                        "unknown exclude key '{}'; use one of: account, category, user",
                        key.trim()
                    )
                })?;
                if !Self::ALLOWED.contains(&field) {
                    return Err(format!(
                        "cannot exclude by '{}'; use one of: account, category, user",
                        field.name()
                    ));
                }
                // A leading `~` on the value means "contains", like in --filter.
                let (contains, value) = match value.strip_prefix('~') {
                    Some(v) => (true, v),
                    None => (false, value),
                };
                let values: Vec<String> = value
                    .split(',')
                    .map(str::trim)
                    .filter(|v| !v.is_empty())
                    .map(String::from)
                    .collect();
                if values.is_empty() {
                    return Err(format!("exclude '{}' has an empty value", field.name()));
                }
                pending = Some((field, contains, values));
            } else {
                match &mut pending {
                    Some((_, _, values)) => values.push(token.to_string()),
                    None => {
                        return Err(format!(
                            "exclude '{token}' has no key; expected key=value, \
                             e.g. account=Cash"
                        ))
                    }
                }
            }
        }
        if let Some(done) = pending.take() {
            self.push_values(done);
        }
        if self.items.is_empty() {
            return Err("empty --exclude argument".to_string());
        }
        Ok(())
    }

    /// One exclusion per value; all of them exclude independently (OR).
    fn push_values(&mut self, (field, contains, values): (Field, bool, Vec<String>)) {
        for value in values {
            self.items.push(Filter {
                field,
                contains,
                value: value.clone(),
                needle: value.to_lowercase(),
            });
        }
    }

    /// Parses one `key=value` / `key=~value` spec.
    #[allow(dead_code)]
    pub fn add_spec(&mut self, spec: &str) -> Result<(), String> {
        let mut filters = Filters::default();
        filters.add_spec(spec)?;
        let filter = filters
            .items
            .into_iter()
            .next()
            .expect("add_spec succeeded, so there is exactly one filter");
        if !Self::ALLOWED.contains(&filter.field) {
            return Err(format!(
                "cannot exclude by '{}'; use one of: account, category, user",
                filter.field.name()
            ));
        }
        self.items.push(filter);
        Ok(())
    }

    #[allow(dead_code)]
    pub fn is_empty(&self) -> bool {
        self.items.is_empty()
    }

    /// True when at least one exclusion uses `field`.
    pub fn uses(&self, field: Field) -> bool {
        self.items.iter().any(|f| f.field == field)
    }

    pub fn describe(&self) -> String {
        self.items
            .iter()
            .map(Filter::describe)
            .collect::<Vec<_>>()
            .join(", ")
    }

    /// True when the transaction matches ANY exclusion (exclusions are OR-ed, in
    /// contrast to filters which are AND-ed). Unattributed rows are never excluded
    /// by a user exclusion, and uncategorised rows never by a category one.
    pub fn matches(
        &self,
        tx: &Transaction,
        account: Option<&Account>,
        category: Option<&Category>,
        actor: Option<&User>,
    ) -> bool {
        self.items.iter().any(|f| match f.field {
            Field::Account => account
                .map(|a| f.matches_text(&a.name))
                // Fall back to the raw id so excluding an unknown account still works.
                .unwrap_or_else(|| f.matches_text(&tx.account_id)),
            Field::Category => category
                .map(|c| category_matches(f, &c.name))
                .unwrap_or(false),
            Field::User => match tx.actor_user_id.as_deref() {
                None => false,
                Some(id) => match actor {
                    Some(u) if u.id == id => user_matches(f, u),
                    _ => f.matches_text(id),
                },
            },
            _ => false,
        })
    }
}

/// A user filter matches the display name, the e-mail or the id, so both
/// `user=Anna`, `user=~anna@` and `user=<guid>` work.
fn user_matches(f: &Filter, user: &User) -> bool {
    f.matches_text(&user.display_name) || f.matches_text(&user.email) || f.matches_text(&user.id)
}

/// Categories support hierarchical names (`Food/Groceries`): `~Food` matches the whole
/// sub-tree while `=Food` only matches the leaf named exactly `Food`.
fn category_matches(f: &Filter, name: &str) -> bool {
    if f.matches_text(name) {
        return true;
    }
    if f.contains {
        // Compare against each path segment as well, so `~Groceries` finds
        // `Food/Groceries` and `~Food` finds `Food/Groceries`.
        name.split(&['/', '|', '>'][..])
            .any(|part| part.trim().to_lowercase() == f.needle)
    } else {
        false
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn spec(s: &str) -> Filters {
        let mut f = Filters::default();
        f.add_spec(s).unwrap();
        f
    }

    #[test]
    fn parses_contains_and_exact() {
        let f = spec("account=~Credit");
        assert_eq!(f.items[0].field, Field::Account);
        assert!(f.items[0].contains);
        assert_eq!(f.items[0].value, "Credit");

        let f = spec("account=Credit");
        assert!(!f.items[0].contains);
        assert_eq!(f.items[0].value, "Credit");

        // `--filter=account=Credit` reaches us as `account=Credit`.
        assert_eq!(f.describe(), "account=Credit");
    }

    #[test]
    fn rejects_bad_specs() {
        let mut f = Filters::default();
        assert!(f.add_spec("account").is_err());
        assert!(f.add_spec("nope=1").is_err());
        assert!(f.add_spec("account=").is_err());
        assert!(f.add_spec("account=~").is_err());
    }

    #[test]
    fn normalises_field_names() {
        assert_eq!(Field::parse("account-type"), Some(Field::AccountType));
        assert_eq!(Field::parse("Account_Type"), Some(Field::AccountType));
        assert_eq!(Field::parse("AccountType"), Some(Field::AccountType));
        assert_eq!(Field::parse("category"), Some(Field::Category));
        assert_eq!(Field::parse("bogus"), None);
    }

    #[test]
    fn resolves_actor_filters() {
        assert_eq!(Field::parse("user"), Some(Field::User));
        assert_eq!(Field::parse("actor-user"), Some(Field::User));
        assert_eq!(Field::parse("Made_By"), Some(Field::User));
        assert_eq!(Field::parse("who"), Some(Field::User));

        let anna = User {
            id: "u-1".into(),
            family_id: "f".into(),
            email: "anna@example.com".into(),
            display_name: "Anna".into(),
        };
        let tx = Transaction {
            id: "t-1".into(),
            owner_id: "kc".into(),
            account_id: "a".into(),
            category_id: None,
            amount: -10.0,
            date: "2026-11-02T00:00:00".into(),
            description: "coffee".into(),
            kind: "Expense".into(),
            target_account_id: None,
            actor_user_id: Some("u-1".into()),
        };

        // Default display name, e-mail and id all match.
        for needle in [
            "user=Anna",
            "user=~anna",
            "user=anna@example.com",
            "user=u-1",
        ] {
            let f = spec(needle);
            assert!(f.uses(Field::User));
            assert!(
                f.transaction_matches(&tx, None, None, Some(&anna)),
                "{needle}"
            );
        }
        assert!(!spec("user=Olga").transaction_matches(&tx, None, None, Some(&anna)));

        // Without a resolved user the raw id still decides.
        assert!(spec("user=u-1").transaction_matches(&tx, None, None, None));
        assert!(!spec("user=Anna").transaction_matches(&tx, None, None, None));

        // Unattributed rows never match a user filter.
        let unattributed = Transaction {
            actor_user_id: None,
            ..tx.clone()
        };
        assert!(!spec("user=~a").transaction_matches(&unattributed, None, None, Some(&anna)));
        assert!(!spec("user=Anna").transaction_matches(&unattributed, None, None, None));
    }

    #[test]
    fn exclusions_parse_and_restrict_fields() {
        let mut e = Exclusions::default();
        e.add_spec("account=Credit").unwrap();
        e.add_spec("user=~Anna").unwrap();
        e.add_spec("category=Food/Groceries").unwrap();
        assert_eq!(e.items.len(), 3);
        assert!(e.uses(Field::Account));
        assert!(e.uses(Field::User));
        assert!(e.uses(Field::Category));
        assert!(!e.uses(Field::Description));

        // Only account, category and user may be excluded.
        let mut e = Exclusions::default();
        assert!(e.add_spec("type=Expense").is_err());
        assert!(e.add_spec("nope=1").is_err());
        assert!(e.add_spec("account=").is_err());
    }

    #[test]
    fn exclusions_accept_multiple_values_per_key() {
        let mut e = Exclusions::default();
        e.add_specs("account=Credit Cash Checking user=Anna")
            .unwrap();
        // Three accounts + one user, each excluded independently.
        assert_eq!(e.items.len(), 4);
        assert_eq!(
            e.items.iter().filter(|f| f.field == Field::Account).count(),
            3
        );

        // Comma-separated values work too.
        let mut e = Exclusions::default();
        e.add_specs("category=Food,Transport").unwrap();
        assert_eq!(e.items.len(), 2);

        // Several keys in one argument, with contains values.
        let mut e = Exclusions::default();
        e.add_specs("account=~Credit category=Food user=anna@x.y")
            .unwrap();
        assert_eq!(e.items.len(), 3);
        assert!(e.items.iter().all(|f| f.field != Field::TransactionType));

        // A bare value without any preceding key is an error.
        let mut e = Exclusions::default();
        assert!(e.add_specs("Credit").is_err());
        assert!(e.add_specs("").is_err());
        assert!(e.add_specs("account=").is_err());
        assert!(e.add_specs("account= type=Cash").is_err());
    }

    #[test]
    fn exclusions_drop_matching_rows() {
        let anna = User {
            id: "u-1".into(),
            family_id: "f".into(),
            email: "anna@example.com".into(),
            display_name: "Anna".into(),
        };
        let account = Account {
            id: "a-1".into(),
            family_id: "f".into(),
            owner_id: "kc".into(),
            name: "Credit Card".into(),
            kind: "CreditCard".into(),
            currency: "EUR".into(),
            initial_balance: 0.0,
        };
        let category = Category {
            id: "c-1".into(),
            owner_id: "kc".into(),
            name: "Food/Groceries".into(),
            kind: "Expense".into(),
            hex_color: "#000000".into(),
        };
        let tx = Transaction {
            id: "t-1".into(),
            owner_id: "kc".into(),
            account_id: "a-1".into(),
            category_id: Some("c-1".into()),
            amount: -10.0,
            date: "2026-11-02T00:00:00".into(),
            description: "coffee".into(),
            kind: "Expense".into(),
            target_account_id: None,
            actor_user_id: Some("u-1".into()),
        };

        for spec in [
            "account=Credit Card",
            "account=~credit",
            "category=Food/Groceries",
            "category=~Food",
            "user=Anna",
            "user=anna@example.com",
            "user=u-1",
        ] {
            let mut e = Exclusions::default();
            e.add_spec(spec).unwrap();
            assert!(
                e.matches(&tx, Some(&account), Some(&category), Some(&anna)),
                "{spec}"
            );
        }

        // A non-matching exclusion keeps the row.
        let mut e = Exclusions::default();
        e.add_spec("account=Cash").unwrap();
        e.add_spec("user=Olga").unwrap();
        assert!(!e.matches(&tx, Some(&account), Some(&category), Some(&anna)));

        // Uncategorised and unattributed rows survive category/user exclusions.
        let bare = Transaction {
            id: "t-2".into(),
            account_id: "a-9".into(),
            category_id: None,
            actor_user_id: None,
            ..tx.clone()
        };
        let mut e = Exclusions::default();
        e.add_spec("category=Food").unwrap();
        e.add_spec("user=Anna").unwrap();
        assert!(!e.matches(&bare, None, None, None));
    }

    #[test]
    fn category_hierarchy() {
        assert!(category_matches(
            &spec("category=~food").items[0],
            "Food/Groceries"
        ));
        assert!(category_matches(
            &spec("category=~Groceries").items[0],
            "Food/Groceries"
        ));
        assert!(!category_matches(
            &spec("category=food").items[0],
            "Food/Groceries"
        ));
        assert!(category_matches(
            &spec("category=Food/Groceries").items[0],
            "Food/Groceries"
        ));
    }
}
