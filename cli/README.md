# afina — console client for the AfinApp API service

A small Rust CLI that logs in to Keycloak the same way `scripts/kc-login.sh` does
and prints a month-to-date summary of the family's transactions grouped by
category (`--group:account` switches to grouping by account). `afina --balance`
shows the current balance of every account (or of a single one).

```
$ afina
Afina  ·  01.11.2026 – 14.11.2026
 ════════════════════════════════════════════════════════════════
 Filter: none (all accounts & categories)

 EXPENSES  ·  by category  ·  11 categories  ·  23 218.35 RUB
 ────────────────────────────────────────────────────────────────
  1. Sport                 8 000.00   34.5%  ███                        1 tx
     02.11.2026 8 000.00  Sovok · alina · MOSCOW RUS · Vict…
  2. Electronics           3 351.00   14.4%  ██                         2 tx
     01.11.2026 2 288.00  Credit · michael · RUS · Aliexpre…
     02.11.2026 1 063.00  Credit · michael · RUS · Aliexpre…
  3. FoodElite             2 781.00   12.0%  ██                         7 tx
     ⋯ 4 more
  4. Renovation            2 188.00    9.4%  ██                         3 tx
  5. Food                  2 128.39    9.2%  ██                         5 tx

 INCOMES  ·  by category  ·  1 category  ·  322 765.05 RUB
 ────────────────────────────────────────────────────────────────
  1. Income                 322 765.05  100.0%  █████████████              2 tx
 ════════════════════════════════════════════════════════════════
 Income:       322 765.05
 Expenses:      23 218.35
 NET:          299 546.70  (you earned 299 546.70)
```

## Build

```sh
cd cli
cargo build --release          # binary at cli/target/release/afina
cargo test                     # unit tests (dates, filters, aggregation, money formatting)
```

Dependencies are just `serde`, `serde_json` and `ureq` (pure Rust TLS) — no system
libraries, no async runtime.

## First run

```sh
afina login          # prompts for username + password (input hidden)
afina                # month-to-date summary
```

`afina login` performs the OIDC *Resource Owner Password Credentials* grant against
Keycloak (`POST {auth_url}/realms/{realm}/protocol/openid-connect/token`) — the same
request as `scripts/kc-login.sh` — and stores the resulting access **and refresh**
tokens. Username/password can also be supplied non-interactively:

```sh
AFINA_USERNAME=me AFINA_PASSWORD=secret afina login
echo "$AFINA_PASSWORD" | afina login --username me --set-password
```

If no valid token is available, a plain `afina` run refreshes it automatically; when
the refresh token itself is dead it prompts for a password (only when stdin is a
terminal, so scripts fail fast instead of hanging). `afina whoami` shows the claims
of the current token, `afina logout` drops the tokens.

## Options

| Option | Meaning |
| --- | --- |
| `-sd`, `--start-date DD.MM.YYYY` | first day of the period (default: 1st of the current month) |
| `-se`, `--end-date DD.MM.YYYY`   | last day of the period (default: today) |
| `--filter KEY=VALUE`             | exact match, repeatable, all filters AND together |
| `--filter KEY=~VALUE`            | substring match (case-insensitive) |
| `--group:category`               | group rows by category — **default** |
| `--group:account`                | group rows by account (`--group account` / `--group=account` also work) |
| `-b`, `--balance [ACCOUNT]`      | show the balance of every account, or of `ACCOUNT` only |
| `--import-sber FILE.pdf`         | import a Sberbank «Выписка по платёжному счёту» PDF statement |
| `--to_account ACCOUNT`           | with `--import-sber`: the account the statement belongs to (default `Sber PDF`) |
| `--sber-transfers`               | with `--import-sber`: import every movement as a two-leg transfer |
| `--dry-run`                      | with `--import*`: validate the file and print the CSV instead of uploading |
| `--no-refresh`                   | never refresh/log in automatically |
| `afina config [options]`         | show settings; with `--api-url/--auth-url/--realm/--client-id/--client-secret` persist new ones |
| `afina login / logout / whoami`  | token management |

Filter keys: `account`, `account-type`, `category`, `description`, `type`
(`Expense`/`Income`/`Transfer`), `currency`, `id`, `user`. Matching is
case-insensitive; category filters also match path segments, so `category=~Food`
includes `Food/Groceries` while `category=Food` only matches the exact name.

`user` filters the transactions by the family member they are attributed to
(`actorUserId`). It matches the display name, the e-mail address or the user id, so
`user=~Anna`, `user=anna@example.com` and `user=<guid>` all work. Transactions that
were not attributed to anyone are hidden by a `user` filter. The family member list
(`GET /api/users`) is only fetched when a `user` filter is present.

```sh
afina -sd 01.01.2026 -se 31.01.2026
afina --group:account                                # same period, per account
afina --filter account=~Credit                       # Credit, AN-Credit, AlphaCrdt…
afina --filter account=Credit                        # only "Credit"
afina --filter account=Credit --filter category=~Food
afina --filter type=Expense --filter account-type=CreditCard
afina --filter user=~Anna                            # only Anna's transactions
afina --filter user=Anna --filter category=~Food     # who spent on food
afina --balance                                     # every account
afina --balance Credit                              # just one account
```

## Importing a Sberbank statement

`afina --import-sber FILE.pdf` reads a Sberbank «Выписка по платёжному счёту»
statement and uploads it through `POST /api/transactions/import`, the same endpoint
`--import` uses. The PDF is parsed by the CLI itself and converted to the CSV the
importer understands, so the server needs no PDF support.

```sh
afina --import-sber sber.pdf --dry-run                # parse and print the CSV only
afina --import-sber sber.pdf --to_account Cash        # upload to the "Cash" account
afina --import-sber sber.pdf --sber-transfers         # every movement as a transfer
```

`--to_account` names the account the rows are booked on; it defaults to `Sber PDF`.
The account is resolved by the importer, so the name must already exist or be
creatable by the usual rules (a new name simply creates a new account).

By default every movement becomes a single income or expense row, with the Sber
category folded into the description (`Перевод СБП · Перевод в …`). With
`--sber-transfers` each movement instead becomes a *pair* of legs — `Transfer Out`
from one account and `Transfer In` to the counterpart `ACCOUNT (перевод)` — which
the importer pairs by amount and date and then links. Use it when the statement
describes money moving between two of your own accounts.

The parser reads the value dates, the times, the categories, the amounts and the
description that continues on the line below each movement, plus the holder, the
account number and the period from the header. Rows it cannot read are reported as
warnings and skipped rather than silently dropped.

## Account balances

`afina --balance` prints the current balance of every account; `afina --balance
ACCOUNT` (`afina balance ACCOUNT`, `--balance=ACCOUNT`) narrows it down to one
account. The name is matched case-insensitively, exact match first and a unique
substring otherwise, so `--balance Credit` never picks the wrong account and
`--balance che` still works.

```
$ afina --balance
Afina  ·  account balances
 ════════════════════════════════════════════════════════════════

  ACCOUNT       TYPE               INITIAL         BALANCE    TX
 ────────────────────────────────────────────────────────────────
  Cash          Cash                  120.00          120.00 RUB     0
  Checking      Checking            1 250.00      301 250.00 RUB     1
  Credit        CreditCard              0.00      -12 345.67 RUB     1
 ────────────────────────────────────────────────────────────────
  TOTAL  RUB  ·  3 accounts  ·  289 024.33

 note: balance = opening balance + every transaction on the account (all dates, not just the period).
```

A balance is **cumulative**: opening balance plus the signed amount of every
transaction on the account (positive income, negative expense, transfers as two
legs — out of the source, into the destination). Because of that, `-sd`/`-se` and
`--filter` do not apply to `--balance`; the CLI says so when you pass them.
Totals are shown per currency and never added across currencies. Transactions that
point at an account you cannot see are counted in a footnote instead of being
dropped silently.

## Report layout

1. **Expenses** grouped by category (or account with `--group:account`), biggest
   total first — percentage share, transaction count and the top 3 items per group.
   Item lines show the *other* dimension (account when grouping by category and
   vice versa), so no information is lost. Expenses without a category land in
   `(Uncategorised)`.
2. **Incomes** grouped the same way, biggest first.
3. **Transfers** between own accounts — shown separately because they are neither
   income nor expense.
4. **Totals** — income, expenses and the net result with an
   “you earned / you lost” verdict.

Mixed currencies are reported in a footnote instead of being silently converted.

## Settings file

`~/.config/afina/cli.saved` (respects `$XDG_CONFIG_HOME`, overridable with
`$AFINA_CLI_CONFIG`), written with `0600` permissions:

```json
{
  "api_url": "http://localhost:5455",
  "auth_url": "http://localhost:8080",
  "realm": "afinapp",
  "client_id": "webfrontend",
  "client_secret": "…",
  "refresh_client_id": "webfrontend",
  "username": "art@a.ru",
  "access_token": "eyJ…",
  "refresh_token": "eyJ…",
  "access_token_expires_at": 1794653294,
  "refresh_token_expires_at": 1794654794,
  "last_login_at": 1794652994
}
```

If a refresh is refused by the original client, the API-service client is tried as
well and remembered in `refresh_client_id`.

Environment overrides: `AFINA_CLI_API_URL` (default `http://localhost:5455`),
`AFINA_CLI_AUTH_URL` (default `http://localhost:8080`), `AFINA_CLI_CONFIG`,
`AFINA_USERNAME`, `AFINA_PASSWORD`.

## Notes

* The API service returns the whole family's transaction list, so filtering by date,
  account/category and user happens in the client.
* Transfers without a `targetAccountId` (common in imported CSV data) are listed as
  `→ (no target)` and counted in a footnote.
