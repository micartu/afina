mod api;
mod auth;
mod config;
mod date;
mod filters;
mod import;
mod report;

use std::process::ExitCode;

use api::{Api, ApiError, Category, Transaction, User};
use auth::{
    agent, base64url_decode, login_with_password, read_line, read_password, RefreshOutcome,
};
use config::{now_unix, Settings, API_URL_ENV, AUTH_URL_ENV, CONFIG_ENV};
use date::CivilDate;
use filters::{Field, Filters};
use report::GroupBy;

const USAGE: &str = "\
Usage: afina [OPTIONS]
       afina login [--username USER] [--set-password]
       afina logout
       afina config [--api-url URL] [--auth-url URL] [--realm REALM]
                     [--client-id ID] [--client-secret SECRET]
       afina config --show
       afina whoami
       afina --import FILE.csv [--dry-run]

Summarises the family's transactions for a period: expenses grouped by category
(largest first), then incomes, then the net result.

Options for the summary (the default command):
  -sd, --start-date DD.MM.YYYY   first day of the period   [default: 1st of this month]
  -se, --end-date   DD.MM.YYYY   last day of the period    [default: today]
  --group:account                group the report by account (default: by category)
  --group:category               group the report by category [default]
  --filter KEY=VALUE             show only matching rows; may be repeated, and all
                                 given filters must match
  --no-refresh                   never refresh/login automatically
  -v, --verbose                  show each group's trend bar and biggest movements
                                 (default: a compact one-line-per-group summary)

Importing a bank CSV export:
  --import PATH                  upload PATH to POST /api/transactions/import; rows
                                 become income/expense, `Transfer In`/`Transfer Out`
                                 pairs are merged into transfers, and rows that
                                 duplicate an existing transaction are skipped
  --dry-run                      with --import: validate the file and show what would
                                 be sent, without uploading anything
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
  afina -sd 01.01.2026 -se 31.01.2026
  afina --filter account=~Credit
  afina --filter account=Credit --filter category=~Food
  afina --filter type=Expense --filter account-type=CreditCard
  afina --filter user=~Anna
  afina --import ~/Downloads/export.csv
  afina --import export.csv --dry-run

Configuration:
  Settings are stored in ~/.config/afina/cli.saved (override with $AFINA_CLI_CONFIG).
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
    import_path: Option<std::path::PathBuf>,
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
    Import,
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
            if cli.dry_run {
                // Validate without uploading: no token, no network, no side effects.
                let path = cli
                    .import_path
                    .as_deref()
                    .unwrap_or(std::path::Path::new(""));
                let doc = import::load(path)?;
                println!("{}", import::describe(&doc));
                println!("dry run: nothing was uploaded");
            } else {
                let doc = import::load(
                    cli.import_path
                        .as_deref()
                        .unwrap_or(std::path::Path::new("")),
                )?;
                eprintln!("{}", import::describe(&doc));
                let result = with_api(&mut settings, &cli, |api| api.import_csv(&doc.text))?;
                print!("{}", import::render(&result));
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

            let (transactions, accounts, categories, users) = fetch_all(&mut settings, &cli)?;
            let report = report::build(
                &transactions,
                &accounts,
                &categories,
                &users,
                start,
                end,
                &cli.filters,
                cli.group_by,
                cli.verbose,
            );
            print!("{}", report::render(&report));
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
            "--import" => {
                let raw = take_value(&flag, &mut iter)?;
                cli.import_path = Some(std::path::PathBuf::from(raw));
                cli.command = Some(Command::Import);
            }
            "--dry-run" => cli.dry_run = true,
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
                    "login" | "auth" => Command::Login,
                    "logout" => Command::Logout,
                    "config" | "setup" => Command::Config,
                    "whoami" => Command::Whoami,
                    _ => return Err(format!("unknown command '{other}'")),
                };
                if let Some(previous) = cli.command {
                    if previous != command {
                        return Err(format!("cannot combine '{other}' with another command"));
                    }
                }
                cli.command = Some(command);
            }
        }
    }

    Ok(ParseOutcome::Run(Box::new(cli)))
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

/// Same as [`ensure_token`] but discards the token (used by `whoami`).
fn do_ensure_token(settings: &mut Settings, cli: &Cli) -> Result<(), String> {
    ensure_token(settings, cli, false).map(|_| ())
}

/// Everything the report needs, fetched in one authenticated round trip.
/// The user list is only fetched when a `user` filter asks for it.
type Snapshot = (
    Vec<Transaction>,
    Vec<api::Account>,
    Vec<Category>,
    Vec<User>,
);

/// Runs `call` with a valid token, refreshing once if the API rejects it.
fn with_api<T>(
    settings: &mut Settings,
    cli: &Cli,
    call: impl Fn(&Api) -> Result<T, ApiError>,
) -> Result<T, String> {
    let mut force_refresh = false;
    for attempt in 0..2 {
        let token = ensure_token(settings, cli, force_refresh)?;
        let api = Api::new(settings, token);
        match call(&api) {
            Ok(value) => return Ok(value),
            Err(e) => {
                if e.is_unauthorized() && attempt == 0 {
                    eprintln!("the API rejected the access token; refreshing");
                    settings.access_token = None;
                    force_refresh = true;
                    continue;
                }
                let hint = match &e {
                    ApiError::Transport(_) => format!(
                        "\nhint: is the API service running at {}? (override with {API_URL_ENV})",
                        settings.api_url
                    ),
                    ApiError::Status { code: 400, .. } => {
                        "\nhint: the import endpoint returns 400 when the CSV has no header row \
                         or is missing `date`/`account`/`amount`."
                            .to_string()
                    }
                    _ => String::new(),
                };
                return Err(format!("{e}{hint}"));
            }
        }
    }
    Err("could not authenticate against the API service".to_string())
}

fn fetch_all(settings: &mut Settings, cli: &Cli) -> Result<Snapshot, String> {
    let mut force_refresh = false;
    for attempt in 0..2 {
        let token = ensure_token(settings, cli, force_refresh)?;
        let api = Api::new(settings, token);
        // `/api/users` is only needed to resolve names for `--filter user=...`.
        let needs_users = cli.filters.uses(Field::User);
        let result = (|| {
            let transactions = api.transactions()?;
            let accounts = api.accounts()?;
            let categories = api.categories()?;
            let users = if needs_users {
                api.users()?
            } else {
                Vec::new()
            };
            Ok::<_, ApiError>((transactions, accounts, categories, users))
        })();
        match result {
            Ok(data) => return Ok(data),
            Err(e) => {
                if e.is_unauthorized() && attempt == 0 {
                    eprintln!("the API rejected the access token; refreshing");
                    settings.access_token = None;
                    force_refresh = true;
                    continue;
                }
                let hint = match &e {
                    ApiError::Transport(_) => format!(
                        "\nhint: is the API service running at {}? (override with {API_URL_ENV})",
                        settings.api_url
                    ),
                    ApiError::Status { code: 404, .. } if needs_users => format!(
                        "\nhint: `--filter user=...` needs GET /api/users, which {} \
                         does not offer.",
                        settings.api_url
                    ),
                    _ => String::new(),
                };
                return Err(format!("{e}{hint}"));
            }
        }
    }
    Err("could not authenticate against the API service".to_string())
}

/// Keeps the environment variables documented in `--help` referenced in code.
#[allow(dead_code)]
const ENV_NAMES: [&str; 3] = [CONFIG_ENV, API_URL_ENV, AUTH_URL_ENV];
