//! `--filter key=value` / `--filter key=~value` handling.
//!
//! Every filter given on the command line must match: filters are combined with AND.
//! Within a single filter, `~` means "contains" (case-insensitive) and the plain form
//! means "equals exactly" (case-insensitive).

use crate::api::{Account, Category, Transaction};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Field {
    Account,
    AccountType,
    Category,
    Description,
    TransactionType,
    Currency,
    Id,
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

    fn matches_text(&self, haystack: &str) -> bool {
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
                 description, type, currency, id",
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
            }
        })
    }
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
