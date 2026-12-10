mod api;
mod auth;
mod balance;
mod config;
mod date;
mod filters;
mod import;
mod report;
mod sber;
mod store;
mod sync;
mod transaction;

use std::process::ExitCode;

use api::Api;
use auth::{
    agent, base64url_decode, login_with_password, read_line, read_password, RefreshOutcome,
};
use config::{now_unix, Settings};
use date::CivilDate;
use filters::{Exclusions, Field, Filters};
use report::GroupBy;
use store::Store;

const USAGE: &str = "\
Usage: afina [OPTIONS]
       afina login [--username USER] [--set-password]
       afina logout
       afina config [--api-url URL] [--auth-url URL] [--realm REALM]
                     [--client-id ID] [--client-secret SECRET]
       afina config --show
       afina whoami
       afina --balance [ACCOUNT]
       afina --import FILE.csv [--dry-run]
       afina --import-sber FILE.pdf --to_account ACCOUNT [--dry-run]
       afina --import-sber FILE.pdf [--dry-run]   (account `Sber PDF`)
       afina --sync
       afina --status

Works on a local SQLite database (~/.config/afina/afina.db) and never touches the
network unless you ask it to. `--import` and `--import-sber` only write locally;
`--sync` is the one command that talks to the server, reconciling both sides so the
local database and the cloud end up with the same records. Reports, balances and filters always read the local database, so they
work offline and are instant.

Summarises the family's transactions for a period: expenses grouped by category
(largest first), then incomes, then the net result.

Options for the summary (the default command):
  -sd, --start-date DD.MM.YYYY   first day of the period   [default: 1st of this month]
  -se, --end-date   DD.MM.YYYY   last day of the period    [default: today]
  --group:account                group the report by account (default: by category)
  --group:category               group the report by category [default]
  --filter KEY=VALUE             show only matching rows; may be repeated, and all
                                 given filters must match
  --exclude KEY=VALUE...         drop matching rows from the calculation; may be
                                 repeated, and one argument may hold several
                                 space- or comma-separated values per key, e.g.
                                 --exclude 'account=Credit Cash user=Anna category=Food'
                                 excludes all of them. Keys: account, category, user
                                 (exact or `~` contains, like --filter values)
  --no-refresh                   never refresh/login automatically
  -v, --verbose                  show each group's trend bar and biggest movements
                                 (default: a compact one-line-per-group summary)

Account balances:
  -b, --balance [ACCOUNT]        show the balance of every account, or of ACCOUNT
                                 only. A balance is opening balance + every
                                 transaction on the account, so -sd/-se and --filter
                                 do not apply. ACCOUNT is matched by name (exact
                                 first, then a unique substring); `afina balance`
                                 and `--balance=ACCOUNT` work as well
  --show_empty                   with --balance: also list accounts whose balance is
                                 zero (to the cent). Without it, empty accounts are
                                 hidden

Importing a bank CSV export:
  --import PATH                  store PATH in the local database; rows become
                                 income/expense, `Transfer In`/`Transfer Out` pairs
                                 are merged into transfers, and rows that duplicate
                                 an existing transaction are skipped. Nothing is
                                 uploaded until `--sync`
  --dry-run                      with --import/--import-sber: validate the file and
                                 show what would be stored, without writing anything

Importing a Sberbank PDF statement:
  --import-sber PATH             read a «Выписка по платёжному счёту» PDF and import
                                 it: every movement is rewritten as a CSV row and
                                 stored by the same local importer as `--import`
  --to_account ACCOUNT           with --import-sber: the account the statement belongs
                                 to. Matched by name (exact first, then a unique
                                 substring) like `--balance`; created if missing.
                                 Defaults to `Sber PDF`
  --sber-transfers               with --import-sber: import each movement as a two-leg
                                 transfer between the account above and a transfer
                                 counterpart instead of income/expense; use it when the
                                 statement only mirrors another account's activity
  --sync                         exchange missing records with the API service in both
                                 directions: first download everything the cloud has
                                 and this database lacks (accounts, categories, users,
                                 transactions), then upload every local row that is not
                                 on the server yet and mark it synced. Uses the access
                                 token stored in cli.saved, refreshing it from the
                                 stored refresh token when it expired; if that fails
                                 too, you are asked to sign in again with username and
                                 password. Re-running is safe: rows keep their ids and
                                 an interrupted sync resumes where it stopped
  --status                       show what the local database holds and how many rows
                                 still wait for `--sync`
  -h, --help                     print this help
  -V, --version                  print the version

Filter keys (repeatable, combined with AND):
  account, account-type, category, description, type, currency, id, user
  KEY=~value   value is contained in the field (case-insensitive; categories also
               match their sub-path, e.g. category=~Food also matches Food/Groceries)
  KEY=value    field equals value exactly (case-insensitive)
  user         the family member the transaction is attributed to; matches the
               display name, the e-mail or the user id (user=~Anna, user=anna@x.y)

Examples:
  afina
  afina --group:account
  afina --balance
  afina --balance Credit
  afina --balance --show_empty
  afina -sd 01.01.2026 -se 31.01.2026
  afina --filter account=~Credit
  afina --filter account=Credit --filter category=~Food
  afina --filter type=Expense --filter account-type=CreditCard
  afina --filter user=~Anna
  afina --exclude account=Credit
  afina --exclude 'account=Credit Cash user=Anna category=Food'
  afina --import ~/Downloads/export.csv
  afina --import export.csv --dry-run
  afina --import-sber sber.pdf --to_account Cash
  afina --status
  afina --sync

Configuration:
  Settings are stored in ~/.config/afina/cli.saved (override with $AFINA_CLI_CONFIG).
  Data lives in ~/.config/afina/afina.db (override with $AFINA_CLI_DB, or point
  $XDG_CONFIG_HOME elsewhere).
  Environment: $AFINA_CLI_API_URL, $AFINA_CLI_AUTH_URL adjust the endpoints.
  Credentials may also come from $AFINA_USERNAME / $AFINA_PASSWORD.
";

const VERSION: &str = concat!("afina ", env!("CARGO_PKG_VERSION"));

#[derive(Debug, Default)]
struct Cli {
    command: Option<Command>,
    start: Option<CivilDate>,
    end: Option<CivilDate>,
    group_by: GroupBy,
    filters: Filters,
    /// Set by `--exclude KEY=VALUE`; rows matching any exclusion are dropped.
    exclusions: Exclusions,
    /// Set by `--balance [ACCOUNT]`; the inner value is the account query, if any.
    balance_account: Option<String>,
    /// Set by `--show_empty`: keep accounts whose balance is zero in `--balance`.
    show_empty: bool,
    import_path: Option<std::path::PathBuf>,
    /// Set by `--import-sber PATH`.
    sber_path: Option<std::path::PathBuf>,
    /// Set by `--to_account NAME`; defaults to [`sber::PDF_ACCOUNT`].
    to_account: Option<String>,
    /// Set by `--sber-transfers`.
    sber_transfers: bool,
    dry_run: bool,
    no_refresh: bool,
    verbose: bool,
    api_url: Option<String>,
    auth_url: Option<String>,
    realm: Option<String>,
    client_id: Option<String>,
    client_secret: Option<String>,
    username: Option<String>,
    password_from_stdin: bool,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Command {
    Report,
    Balance,
    Import,
    SberImport,
    Sync,
    Status,
    Login,
    Logout,
    Config,
    Whoami,
}

enum ParseOutcome {
    Run(Box<Cli>),
    Print(String),
}

fn main() -> ExitCode {
    match run() {
        Ok(()) => ExitCode::SUCCESS,
        Err(message) => {
            eprintln!("error: {message}");
            ExitCode::FAILURE
        }
    }
}

fn run() -> Result<(), String> {
    let cli = match parse_args(std::env::args().skip(1).collect()) {
        Ok(ParseOutcome::Run(cli)) => *cli,
        Ok(ParseOutcome::Print(text)) => {
            println!("{text}");
            return Ok(());
        }
        Err(e) => {
            eprintln!("error: {e}\n\n{USAGE}");
            return Err("invalid command line".to_string());
        }
    };

    let (mut settings, warning) = Settings::load();
    if let Some(w) = warning {
        eprintln!("warning: {w} (using defaults)");
    }

    // Endpoint overrides from the command line win over the saved settings.
    let mut settings_changed = false;
    for (slot, value) in [
        (&mut settings.api_url, cli.api_url.clone()),
        (&mut settings.auth_url, cli.auth_url.clone()),
        (&mut settings.realm, cli.realm.clone()),
        (&mut settings.client_id, cli.client_id.clone()),
        (&mut settings.client_secret, cli.client_secret.clone()),
    ] {
        if let Some(v) = value {
            *slot = v;
            settings_changed = true;
        }
    }

    match cli.command.unwrap_or(Command::Report) {
        Command::Config => {
            if settings_changed {
                settings.save()?;
                println!("saved {}\n", Settings::path().display());
            }
            println!("{}", settings.summary());
            println!("settings:  {}", Settings::path().display());
            println!("token:     {}", describe_access_token(&settings));
            println!("refresh:   {}", describe_refresh_token(&settings));
            println!(
                "username:  {}",
                if settings.username.is_empty() {
                    "-"
                } else {
                    &settings.username
                }
            );
        }
        Command::Whoami => {
            // Make sure the token is usable before printing identity claims.
            do_ensure_token(&mut settings, &cli)?;
            println!("{}", describe_identity(&settings));
        }
        Command::Logout => {
            settings.clear_tokens();
            settings.save()?;
            println!(
                "logged out; tokens removed from {}",
                Settings::path().display()
            );
        }
        Command::Login => {
            settings.save()?;
            do_login(&mut settings, &cli)?;
            settings.save()?;
            print_token_info(&settings);
        }
        Command::Import => {
            // The CSV becomes local rows; nothing is uploaded until `--sync`.
            let path = cli
                .import_path
                .as_deref()
                .unwrap_or(std::path::Path::new(""));
            let doc = import::load(path)?;
            eprintln!("{}", import::describe(&doc));

            let store = Store::open()?;
            let result = import::import(&doc, &store, cli.dry_run)?;
            print!("{}", import::render(&result));
            if cli.dry_run {
                println!("dry run: nothing was written to {}", store.display_path());
            } else {
                print_pending_hint(&store);
            }
            if !result.is_clean() {
                return Err(format!(
                    "{} row(s) could not be imported",
                    result.errors.len()
                ));
            }
        }
        Command::SberImport => {
            // The PDF is converted to the CSV the API already understands, so a Sber
            // statement goes through exactly the same importer as a CSV export.
            let path = cli.sber_path.clone().ok_or_else(|| {
                "--import-sber requires a PDF file, e.g. `afina --import-sber sber.pdf`".to_string()
            })?;
            let statement = sber::load(&path)?;
            let account = cli
                .to_account
                .clone()
                .unwrap_or_else(|| sber::PDF_ACCOUNT.to_string());

            // Transfers need a counterpart account; without one the movement would be
            // stored as a plain expense and lose its other side.
            let counterpart = if cli.sber_transfers {
                format!("{account} (перевод)")
            } else {
                String::new()
            };
            let csv = statement.to_csv(&account, &counterpart, cli.sber_transfers);

            if cli.dry_run {
                println!("{}", sber::describe(&statement));
                println!("  account: {account}");
                if cli.sber_transfers {
                    println!("  mode: transfers (both legs, counterpart {counterpart})");
                } else {
                    println!("  mode: income/expense");
                }
                println!("\n{csv}");
                println!("dry run: nothing was written");
            } else {
                eprintln!("{}", sber::describe(&statement));
                eprintln!("  account: {account}");
                // The generated CSV goes through the same local importer as a bank export.
                let store = Store::open()?;
                let doc = import::from_text(&csv, &path)?;
                let result = import::import(&doc, &store, false)?;
                print!("{}", import::render(&result));
                print_pending_hint(&store);
                if !result.is_clean() {
                    return Err(format!(
                        "{} row(s) could not be imported",
                        result.errors.len()
                    ));
                }
            }
        }
        Command::Report => {
            let today = CivilDate::today();
            let start = cli.start.unwrap_or_else(|| today.first_of_month());
            let end = cli.end.unwrap_or(today);
            if start > end {
                return Err(format!("start date {start} is after end date {end}"));
            }

            // Everything is read from the local database; `--sync` is what fills it.
            let store = Store::open()?;
            let transactions = store.transactions()?;
            let accounts = store.accounts()?;
            let categories = store.categories()?;
            // Only needed to resolve `user=...` specs to a name.
            let users = if cli.filters.uses(Field::User) || cli.exclusions.uses(Field::User) {
                store.users()?
            } else {
                Vec::new()
            };
            let report = report::build(
                &transactions,
                &accounts,
                &categories,
                &users,
                start,
                end,
                &cli.filters,
                &cli.exclusions,
                cli.group_by,
                cli.verbose,
            );
            print!("{}", report::render(&report));
        }
        Command::Balance => {
            // A balance is cumulative, so the period and the row filters do not apply.
            if cli.start.is_some() || cli.end.is_some() {
                eprintln!("note: --balance is cumulative; -sd/-se are ignored");
            }
            if cli.start.is_none() && cli.end.is_none() && !cli.filters.is_empty() {
                eprintln!(
                    "note: --balance ignores --filter; use `--balance ACCOUNT` to narrow it down"
                );
            }
            let store = Store::open()?;
            let accounts = store.accounts()?;
            let transactions = store.transactions()?;
            let balances = balance::build(
                &accounts,
                &transactions,
                cli.balance_account.as_deref(),
                cli.show_empty,
            )?;
            print!("{}", balance::render(&balances));
        }
        Command::Status => {
            let store = Store::open()?;
            print!("{}", describe_store(&store)?);
        }
        Command::Sync => {
            let store = Store::open()?;
            // Never short-circuit on an empty local database: the cloud may hold records
            // this machine has never seen, and pulling them is half of what --sync does.
            let pending = store.pending()?;
            if pending.is_empty() {
                eprintln!(
                    "no local rows to upload; checking {} for records missing here",
                    settings.api_url
                );
            } else {
                eprintln!("uploading {} to {}", pending.describe(), settings.api_url);
            }
            // The stored access token is used as-is; when it expired it is refreshed from
            // the stored refresh token, exactly like the other API commands did before.
            let report = sync_with_retry(&mut settings, &cli, &store)?;
            print!("{}", sync::render(&report));
            if !report.is_clean() {
                return Err(format!(
                    "{} row(s) could not be synced; they stay local and are retried next run",
                    report.errors.len()
                ));
            }
        }
    }

    Ok(())
}

fn parse_args(args: Vec<String>) -> Result<ParseOutcome, String> {
    let mut cli = Cli::default();
    let mut iter = args.into_iter().peekable();

    while let Some(arg) = iter.next() {
        // Accept both `--key value` and `--key=value`.
        let (flag, inline) = match arg.split_once('=') {
            Some((f, v)) if f.starts_with('-') => (f.to_string(), Some(v.to_string())),
            _ => (arg.clone(), None),
        };
        let take_value =
            |name: &str, iter: &mut std::iter::Peekable<std::vec::IntoIter<String>>| {
                if let Some(v) = inline.clone() {
                    return Ok(v);
                }
                match iter.next() {
                    Some(v) => Ok(v),
                    None => Err(format!("option {name} requires a value")),
                }
            };

        match flag.as_str() {
            "-h" | "--help" | "help" => return Ok(ParseOutcome::Print(USAGE.to_string())),
            "-V" | "--version" => return Ok(ParseOutcome::Print(VERSION.to_string())),
            "-sd" | "--start-date" | "--from" => {
                let raw = take_value(&flag, &mut iter)?;
                cli.start = Some(parse_date(&raw, &flag)?);
            }
            "-se" | "--end-date" | "--to" => {
                let raw = take_value(&flag, &mut iter)?;
                cli.end = Some(parse_date(&raw, &flag)?);
            }
            // `--group:account` / `--group:category` (also `--group account`).
            // `--group` itself never takes a value: `:value` is part of the flag.
            "--group" | "--group-by" => {
                let raw = if let Some(v) = inline.clone() {
                    v
                } else {
                    match iter.peek() {
                        Some(v) if !v.starts_with('-') => iter.next().unwrap_or_default(),
                        _ => {
                            return Err(format!(
                                "option {flag} requires a value: category or account"
                            ))
                        }
                    }
                };
                cli.group_by = parse_group(&raw)?;
            }
            f if f.starts_with("--group:") => {
                cli.group_by = parse_group(&f["--group:".len()..])?;
            }
            f if f.starts_with("--group-by:") => {
                cli.group_by = parse_group(&f["--group-by:".len()..])?;
            }
            "--filter" | "-f" => {
                let raw = take_value(&flag, &mut iter)?;
                cli.filters.add_spec(&raw)?;
            }
            // `--exclude account=Credit Cash user=Anna …`: repeatable, and a single
            // argument may hold several space- or comma-separated values per key.
            "--exclude" | "-x" => {
                let raw = take_value(&flag, &mut iter)?;
                cli.exclusions.add_specs(&raw)?;
            }
            "--import" => {
                let raw = take_value(&flag, &mut iter)?;
                cli.import_path = Some(std::path::PathBuf::from(raw));
                set_command(&mut cli, Command::Import)?;
            }
            "--import-sber" => {
                let raw = take_value(&flag, &mut iter)?;
                cli.sber_path = Some(std::path::PathBuf::from(raw));
                set_command(&mut cli, Command::SberImport)?;
            }
            "--to_account" | "--to-account" => {
                let raw = take_value(&flag, &mut iter)?;
                let raw = raw.trim().to_string();
                if raw.is_empty() {
                    return Err(format!("option {flag} requires a non-empty account name"));
                }
                cli.to_account = Some(raw);
            }
            "--sber-transfers" => cli.sber_transfers = true,
            // `--balance` shows every account; a following non-flag argument (or
            // `--balance=ACCOUNT`) narrows it down to that account.
            "--balance" | "-b" | "balances" => {
                set_command(&mut cli, Command::Balance)?;
                let mut value = inline.clone();
                if value.is_none()
                    && matches!(iter.peek(), Some(next) if !next.starts_with('-')
                        && !is_command_word(next))
                {
                    value = iter.next();
                }
                if let Some(v) = value {
                    let v = v.trim().to_string();
                    if !v.is_empty() {
                        cli.balance_account = Some(v);
                    }
                }
            }
            "--dry-run" => cli.dry_run = true,
            // `--show_empty` only affects `--balance`: accounts sitting at exactly 0 are
            // hidden by default and listed when this flag is given.
            "--show_empty" | "--show-empty" => cli.show_empty = true,
            // `--sync` uploads the local rows that are not synced yet, using the tokens
            // stored in cli.saved (refreshed automatically when the access token expired).
            "--sync" => set_command(&mut cli, Command::Sync)?,
            "--status" => set_command(&mut cli, Command::Status)?,
            "--verbose" | "-v" => cli.verbose = true,
            "--no-refresh" => cli.no_refresh = true,
            "--api-url" => cli.api_url = Some(take_value(&flag, &mut iter)?),
            "--auth-url" | "--keycloak-url" => cli.auth_url = Some(take_value(&flag, &mut iter)?),
            "--realm" => cli.realm = Some(take_value(&flag, &mut iter)?),
            "--client-id" => cli.client_id = Some(take_value(&flag, &mut iter)?),
            "--client-secret" => cli.client_secret = Some(take_value(&flag, &mut iter)?),
            "--username" | "-u" => cli.username = Some(take_value(&flag, &mut iter)?),
            "--set-password" | "--password-stdin" => cli.password_from_stdin = true,
            "--show" => {} // accepted for symmetry with `config`; output is always shown
            other if other.starts_with('-') => {
                return Err(format!("unknown option '{other}'"));
            }
            other => {
                let command = match other {
                    "report" | "summary" => Command::Report,
                    "balance" | "balances" => Command::Balance,
                    "login" | "auth" => Command::Login,
                    "logout" => Command::Logout,
                    "config" | "setup" => Command::Config,
                    "whoami" => Command::Whoami,
                    "status" => Command::Status,
                    // `afina balance Cash` / `afina balance=Cash`: a bare word after
                    // `--balance` is the account to show, not an unknown command.
                    _ if cli.command == Some(Command::Balance) => {
                        if cli.balance_account.is_some() {
                            return Err(format!("cannot combine '{other}' with another command"));
                        }
                        cli.balance_account = Some(other.to_string());
                        continue;
                    }
                    _ => return Err(format!("unknown command '{other}'")),
                };
                set_command(&mut cli, command)?;
            }
        }
    }

    Ok(ParseOutcome::Run(Box::new(cli)))
}

/// Words that name a command; `--balance` must not swallow them as an account name.
fn is_command_word(word: &str) -> bool {
    matches!(
        word,
        "report"
            | "summary"
            | "balance"
            | "balances"
            | "login"
            | "auth"
            | "logout"
            | "config"
            | "setup"
            | "whoami"
            | "sync"
            | "status"
    )
}

/// Records the command, rejecting two different commands in the same invocation.
fn set_command(cli: &mut Cli, command: Command) -> Result<(), String> {
    if let Some(previous) = cli.command {
        if previous != command {
            return Err(format!(
                "cannot combine '{}' with another command",
                command.name()
            ));
        }
    }
    cli.command = Some(command);
    Ok(())
}

impl Command {
    fn name(self) -> &'static str {
        match self {
            Command::Report => "report",
            Command::Balance => "balance",
            Command::Import => "import",
            Command::SberImport => "import-sber",
            Command::Sync => "sync",
            Command::Status => "status",
            Command::Login => "login",
            Command::Logout => "logout",
            Command::Config => "config",
            Command::Whoami => "whoami",
        }
    }
}

fn parse_group(raw: &str) -> Result<GroupBy, String> {
    GroupBy::parse(raw).ok_or_else(|| {
        format!("invalid group '{raw}'; use --group:category (default) or --group:account")
    })
}

fn parse_date(raw: &str, flag: &str) -> Result<CivilDate, String> {
    CivilDate::parse_ddmmyyyy(raw).ok_or_else(|| {
        format!("invalid date '{raw}' for {flag}; expected dd.MM.YYYY (e.g. 01.11.2026)")
    })
}

fn format_timestamp(unix: i64) -> String {
    let date = CivilDate::from_unix_days(unix.div_euclid(86_400));
    let secs = unix.rem_euclid(86_400);
    format!(
        "{} {:02}:{:02} UTC",
        date.to_ddmmyyyy(),
        secs / 3600,
        (secs % 3600) / 60
    )
}

fn describe_access_token(settings: &Settings) -> String {
    match &settings.access_token {
        Some(_) => match settings.access_token_expires_at {
            Some(exp) if exp > now_unix() => format!(
                "valid until {} ({} min left)",
                format_timestamp(exp),
                (exp - now_unix()) / 60
            ),
            Some(exp) => format!(
                "expired at {} (refreshes on next run)",
                format_timestamp(exp)
            ),
            None => "present (expiry unknown)".to_string(),
        },
        None => "none".to_string(),
    }
}

fn describe_refresh_token(settings: &Settings) -> String {
    match settings.refresh_token.as_deref() {
        Some(t) if !t.is_empty() => match settings.refresh_token_expires_at {
            Some(exp) if exp > now_unix() => format!(
                "valid until {} (client {})",
                format_timestamp(exp),
                settings.refresh_client_id()
            ),
            Some(exp) => format!("expired at {} (login again)", format_timestamp(exp)),
            None => "present (expiry unknown)".to_string(),
        },
        _ => "none".to_string(),
    }
}

fn describe_identity(settings: &Settings) -> String {
    match settings.access_token.as_deref().and_then(jwt_claims) {
        Some(claims) => {
            let mut out = String::new();
            for key in ["preferred_username", "email", "name", "sub", "azp", "aud"] {
                if let Some(v) = claims.get(key) {
                    let text = match v {
                        serde_json::Value::String(s) => s.clone(),
                        other => other.to_string(),
                    };
                    out.push_str(&format!("{key:>19}: {text}\n"));
                }
            }
            if let Some(exp) = claims.get("exp").and_then(|v| v.as_i64()) {
                out.push_str(&format!("{:>19}: {}\n", "exp", format_timestamp(exp)));
            }
            out.trim_end().to_string()
        }
        None => "authenticated (access token is not a readable JWT)".to_string(),
    }
}

fn print_token_info(settings: &Settings) {
    println!("logged in as {}\n", settings.username);
    println!("  access token:  {}", describe_access_token(settings));
    println!("  refresh token: {}", describe_refresh_token(settings));
}

fn jwt_claims(token: &str) -> Option<serde_json::Value> {
    let payload = token.split('.').nth(1)?;
    let bytes = base64url_decode(payload)?;
    serde_json::from_slice(&bytes).ok()
}

/// Interactive password-grant login (the Rust twin of `scripts/kc-login.sh`).
fn do_login(settings: &mut Settings, cli: &Cli) -> Result<(), String> {
    let username = match cli
        .username
        .clone()
        .or_else(|| std::env::var("AFINA_USERNAME").ok())
        .filter(|u| !u.trim().is_empty())
    {
        Some(u) => u,
        None => {
            let prompt = if settings.username.is_empty() {
                "Username: ".to_string()
            } else {
                format!("Username [{}]: ", settings.username)
            };
            let entered = read_line(&prompt)?;
            if entered.is_empty() {
                settings.username.clone()
            } else {
                entered
            }
        }
    };
    if username.is_empty() {
        return Err("a username is required".to_string());
    }

    let password = if cli.password_from_stdin {
        use std::io::BufRead;
        let mut line = String::new();
        std::io::stdin()
            .lock()
            .read_line(&mut line)
            .map_err(|e| format!("cannot read password from stdin: {e}"))?;
        line.trim_end_matches(['\r', '\n']).to_string()
    } else if let Ok(p) = std::env::var("AFINA_PASSWORD") {
        p
    } else {
        read_password(&format!("Password for {username}: "))?
    };

    if password.is_empty() {
        return Err("a password is required".to_string());
    }

    let http = agent();
    login_with_password(&http, settings, &username, &password).map_err(|e| {
        format!(
            "{e}\n(api={} auth={} realm={} client={})",
            settings.api_url, settings.auth_url, settings.realm, settings.client_id
        )
    })
}

/// Returns a usable access token, refreshing or logging in as needed.
fn ensure_token(settings: &mut Settings, cli: &Cli, force_refresh: bool) -> Result<String, String> {
    let http = agent();

    if !force_refresh && settings.access_token_fresh() {
        if let Some(token) = settings.access_token.clone() {
            return Ok(token);
        }
    }

    if settings.has_refresh_token() && !cli.no_refresh {
        if !force_refresh && settings.has_stale_access_token() {
            eprintln!("access token expired");
        }
        match auth::refresh(&http, settings)? {
            RefreshOutcome::Refreshed => {
                settings.save()?;
                eprintln!("token refreshed");
                if let Some(token) = settings.access_token.clone() {
                    return Ok(token);
                }
            }
            RefreshOutcome::Rejected(reason) => {
                settings.refresh_token = None;
                settings.refresh_token_expires_at = None;
                settings.access_token = None;
                let _ = settings.save();
                eprintln!("refresh token is no longer valid ({reason}); a new login is required");
            }
        }
    } else if settings.has_stale_access_token() && !force_refresh {
        eprintln!(
            "access token expired and {}",
            if settings.has_refresh_token() {
                "--no-refresh was given, so it will not be renewed"
            } else {
                "no refresh token is stored"
            }
        );
    }

    if cli.no_refresh && !force_refresh {
        return Err(
            "no valid access token available and --no-refresh was given; run `afina login`"
                .to_string(),
        );
    }

    // A fresh password login would need a prompt; never block a non-interactive run.
    let interactive = std::io::IsTerminal::is_terminal(&std::io::stdin())
        || std::env::var("AFINA_PASSWORD").is_ok();
    if !interactive {
        return Err(
            "no valid access token; run `afina login` (stdin is not a terminal)".to_string(),
        );
    }

    eprintln!("Signing in to Keycloak ({})", settings.auth_url);
    do_login(settings, cli)?;
    settings.save()?;
    print_token_info(settings);
    settings
        .access_token
        .clone()
        .ok_or_else(|| "login did not return an access token".to_string())
}

/// Uploads the local rows with the stored tokens, renewing them when the API rejects
/// them.
///
/// Three attempts at most, mirroring what the API-first commands used to do:
/// 1. the stored access token is used as-is (refreshed from the refresh token when it
///    expired locally — [`ensure_token`] does that);
/// 2. if the API still rejects it, the access token is dropped and refreshed;
/// 3. if the refresh token is dead too, the user is asked to sign in with
///    username + password, exactly like `afina login`.
///
/// A failed sync never loses work: each accepted row is committed as it arrives, so the
/// retry picks up the rows that are still `synced = 0`.
fn sync_with_retry(
    settings: &mut Settings,
    cli: &Cli,
    store: &Store,
) -> Result<sync::SyncReport, String> {
    // Stage 1: stored access token (refreshed locally when it is already expired).
    let token = ensure_token(settings, cli, false)?;
    let report = sync::run(store, &Api::new(settings, token))?;
    if !report.unauthorized {
        return Ok(report);
    }

    // Stage 2: the API rejected the token even though it looked usable — mint a new one
    // from the stored refresh token.
    eprintln!("the API rejected the access token; refreshing it");
    settings.access_token = None;
    // `ensure_token` falls through to an interactive login itself when the refresh token
    // is dead, so a failure here means it could not ask (or --no-refresh was given).
    let token = ensure_token(settings, cli, true)?;
    let report = sync::run(store, &Api::new(settings, token))?;
    if !report.unauthorized {
        return Ok(report);
    }

    // Stage 3: the refresh token is dead too, so ask for username + password and retry.
    let token = reauth(
        settings,
        cli,
        "the stored tokens are no longer valid".to_string(),
    )?;
    let report = sync::run(store, &Api::new(settings, token))?;
    if report.unauthorized {
        return Err(
            "the API rejected a freshly issued token; check the API service configuration"
                .to_string(),
        );
    }
    Ok(report)
}

/// Signs in with username + password — the same prompt `afina login` uses — and returns
/// the new access token. `reason` explains why the stored tokens were not enough.
fn reauth(settings: &mut Settings, cli: &Cli, reason: String) -> Result<String, String> {
    if cli.no_refresh {
        return Err(format!(
            "{reason}; --no-refresh was given, so run `afina login` to sign in"
        ));
    }
    eprintln!("{reason}");
    eprintln!("Signing in to Keycloak ({})", settings.auth_url);
    settings.clear_tokens();
    settings.save()?;
    do_login(settings, cli)?;
    settings.save()?;
    print_token_info(settings);
    settings
        .access_token
        .clone()
        .ok_or_else(|| "login did not return an access token".to_string())
}

/// Same as [`ensure_token`] but discards the token (used by `whoami`).
fn do_ensure_token(settings: &mut Settings, cli: &Cli) -> Result<(), String> {
    ensure_token(settings, cli, false).map(|_| ())
}

/// One-line nudge after a local import: the rows are only on this machine until a sync.
fn print_pending_hint(store: &Store) {
    if let Ok(pending) = store.pending() {
        if !pending.is_empty() {
            println!(
                "{} local row(s) not synced yet; run `afina --sync` to upload them",
                pending.transactions + pending.accounts + pending.categories
            );
        }
    }
}

/// `afina --status`: what is stored locally and what still waits for a sync.
fn describe_store(store: &Store) -> Result<String, String> {
    let transactions = store.transactions()?.len();
    let accounts = store.accounts()?.len();
    let categories = store.categories()?.len();
    let users = store.users()?.len();
    let pending = store.pending()?;
    let last_sync = store
        .meta("last_sync_at")
        .and_then(|v| v.parse::<i64>().ok())
        .map(format_timestamp)
        .unwrap_or_else(|| "never".to_string());

    let mut out = String::new();
    out.push_str(&format!("database:   {}\n", store.display_path()));
    out.push_str(&format!(
        "stored:     {transactions} transaction(s), {accounts} account(s), \
         {categories} categor(y/ies), {users} user(s)\n"
    ));
    out.push_str(&format!(
        "unsynced:   {} transaction(s), {} account(s), {} categor(y/ies)\n",
        pending.transactions, pending.accounts, pending.categories
    ));
    out.push_str(&format!("last sync:  {last_sync}\n"));
    Ok(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn parse(args: &[&str]) -> Result<Cli, String> {
        match parse_args(args.iter().map(|s| s.to_string()).collect())? {
            ParseOutcome::Run(cli) => Ok(*cli),
            ParseOutcome::Print(_) => Err("printed instead of running".to_string()),
        }
    }

    #[test]
    fn balance_without_account_lists_everything() {
        for args in [
            vec!["--balance"],
            vec!["-b"],
            vec!["balance"],
            vec!["balances"],
        ] {
            let cli = parse(&args).unwrap();
            assert_eq!(cli.command, Some(Command::Balance), "{args:?}");
            assert_eq!(cli.balance_account, None, "{args:?}");
        }
    }

    #[test]
    fn balance_accepts_an_account_name() {
        for (args, expected) in [
            (vec!["--balance", "Credit"], "Credit"),
            (vec!["--balance=Credit"], "Credit"),
            (vec!["-b", "Credit"], "Credit"),
            (vec!["balance", "Credit"], "Credit"),
            // A name with a space survives quoting as one argument.
            (vec!["--balance", "Credit Card"], "Credit Card"),
        ] {
            let cli = parse(&args).unwrap();
            assert_eq!(cli.command, Some(Command::Balance), "{args:?}");
            assert_eq!(cli.balance_account.as_deref(), Some(expected), "{args:?}");
        }
    }

    #[test]
    fn balance_does_not_swallow_the_next_option() {
        let cli = parse(&["--balance", "--no-refresh"]).unwrap();
        assert_eq!(cli.command, Some(Command::Balance));
        assert_eq!(cli.balance_account, None);
        assert!(cli.no_refresh);

        let cli = parse(&["--balance", "-sd", "01.01.2026"]).unwrap();
        assert_eq!(cli.balance_account, None);
        assert_eq!(cli.start, CivilDate::new(2026, 1, 1));
    }

    #[test]
    fn balance_combines_with_filters_and_verbose() {
        let cli = parse(&["--balance", "--filter", "account=~Credit", "-v"]).unwrap();
        assert_eq!(cli.command, Some(Command::Balance));
        assert_eq!(cli.balance_account, None);
        assert!(cli.filters.uses(Field::Account));
        assert!(cli.verbose);
    }

    #[test]
    fn balance_rejects_a_second_account_or_command() {
        assert!(parse(&["--balance", "Cash", "Credit"]).is_err());
        assert!(parse(&["--balance", "--import", "a.csv"]).is_err());
        assert!(parse(&["--balance", "whoami"]).is_err());
    }

    #[test]
    fn show_empty_defaults_to_hiding_empty_accounts() {
        for args in [
            vec!["--balance"],
            vec!["balance"],
            vec!["balances"],
            vec!["--balance", "Cash"],
            vec!["--balance=Cash"],
        ] {
            let cli = parse(&args).unwrap();
            assert!(!cli.show_empty, "{args:?}");
        }
    }

    #[test]
    fn show_empty_is_accepted_with_balance() {
        for args in [
            vec!["--balance", "--show_empty"],
            vec!["--show_empty", "--balance"],
            vec!["--balance", "Cash", "--show_empty"],
            vec!["--balance", "--show-empty"],
            vec!["--balance", "-v", "--show_empty"],
        ] {
            let cli = parse(&args).unwrap();
            assert_eq!(cli.command, Some(Command::Balance), "{args:?}");
            assert!(cli.show_empty, "{args:?}");
        }
        // The account is still read when --show_empty comes first.
        let cli = parse(&["--show_empty", "--balance", "Cash"]).unwrap();
        assert_eq!(cli.balance_account.as_deref(), Some("Cash"));
    }
}
