//! `afina --import-sber <file.pdf> --to_account <account>` — imports a Sberbank
//! («Выписка по платёжному счёту») PDF statement.
//!
//! The API's importer only understands the CSV export
//! (`AfinApp.ApiService/Features/Transactions/TransactionCsvParser.cs`), so the PDF is
//! converted here into equivalent CSV text and uploaded through the same
//! `POST /api/transactions/import` endpoint. That keeps a single place (the API) that
//! decides how rows become accounts, categories and transfers.
//!
//! The PDF is parsed without external crates:
//!
//! * the file is read from the *end* (the cross-reference table sits there), so an
//!   object whose body lives in a compressed object stream (`/ObjStm`, what the
//!   JasperReports writer used by Sber produces) is found just as well as a plain one;
//! * text is decoded through each font's `/ToUnicode` CMap, because the embedded
//!   subset fonts use `Identity-H` with glyph ids that mean nothing on their own;
//! * runs of text are grouped into visual lines by their `Tm` position, which is how
//!   the statement's columns are recovered (date | category | amount | balance).
//!
//! A statement row looks like this in the extracted text:
//!
//! ```text
//! 17.11.2026  18:23  Перевод СБП           47 000,00    0,00
//! 17.11.2026  110576 Перевод в Gazprombank. Операция по счету ****4508
//! ```

use std::path::{Path, PathBuf};

use crate::date::CivilDate;

/// The account column of the generated CSV. The CLI resolves it to a real account id
/// before uploading, so the name only has to be stable and readable.
pub const PDF_ACCOUNT: &str = "Sber PDF";

/// The transfer markers the API's importer recognises (see `TransactionCsvParser`).
/// Both legs are required: the importer pairs them on magnitude + value date.
const TRANSFER_OUT: &str = "Transfer Out";
const TRANSFER_IN: &str = "Transfer In";

/// Header written for the generated CSV; the API needs `date`, `account` and `amount`.
const CSV_HEADER: &str =
    "date,time,account,amount,currency,original amount,original currency,category,parent,payee,location,project,notes";

/// A validated statement ready to be turned into CSV.
#[derive(Debug)]
pub struct Statement {
    pub path: PathBuf,
    /// Money movements, newest first (the order the bank prints them in).
    pub rows: Vec<Row>,
    /// Header facts shown to the user ("период", account number, …).
    pub account_number: Option<String>,
    pub holder: Option<String>,
    pub period: Option<String>,
    /// Problems that did not stop the import (unreadable rows, unknown signs, …).
    pub warnings: Vec<String>,
}

#[derive(Debug, Clone, PartialEq)]
pub struct Row {
    /// Value date of the operation.
    pub date: CivilDate,
    /// Time of the operation (`HH:MM`) when the statement prints one.
    pub time: Option<String>,
    /// `Перевод СБП`, `Прочие операции`, … as printed by the bank.
    pub category: String,
    /// Full description, including the continuation line (`Операция по счету ****4508`).
    pub description: String,
    /// Signed amount in the account currency: positive for money coming in.
    pub amount: f64,
}

impl Statement {
    /// Renders the statement as the CSV text the API's importer expects.
    ///
    /// The statement is *always* a single account, so it must not be uploaded with the
    /// bank's own account name: the importer creates an account per distinct name, and
    /// the account number in the description differs from run to run. `account` is the
    /// name the caller resolved from `--to_account`; `transfer_account` is the account
    /// on the other side of a transfer, used for its two legs.
    pub fn to_csv(&self, account: &str, transfer_account: &str, transfers: bool) -> String {
        let mut out = String::from(CSV_HEADER);
        out.push('\n');

        for row in &self.rows {
            let date = row.date.to_iso();
            let time = row.time.clone().unwrap_or_default();
            let amount = format_amount(row.amount);
            let description = escape(&row.description);

            if transfers {
                // Two legs with opposite signs: the importer pairs them by magnitude and
                // date, then links the accounts. `project` is where a marker is looked for.
                //
                // Money leaving this account is a departure *from* it, money arriving is a
                // departure from the counterpart — the side follows the sign, not the row.
                let (from, to) = if row.amount < 0.0 {
                    (account, transfer_account)
                } else {
                    (transfer_account, account)
                };
                out.push_str(&csv_row(
                    &date,
                    &time,
                    &escape(from),
                    &format_amount(-row.amount.abs()),
                    &description,
                    TRANSFER_OUT,
                ));
                out.push_str(&csv_row(
                    &date,
                    &time,
                    &escape(to),
                    &format_amount(row.amount.abs()),
                    &description,
                    TRANSFER_IN,
                ));
            } else {
                out.push_str(&csv_row(
                    &date,
                    &time,
                    &escape(account),
                    &amount,
                    &category_with(&row.category, &row.description),
                    "",
                ));
            }
        }

        out
    }

    /// Total money in and out, for the pre-flight summary.
    pub fn totals(&self) -> (f64, f64) {
        let mut income = 0.0;
        let mut expenses = 0.0;
        for row in &self.rows {
            if row.amount >= 0.0 {
                income += row.amount;
            } else {
                expenses -= row.amount;
            }
        }
        (income, expenses)
    }
}

/// One CSV data row in the column order the API expects:
/// `date,time,account,amount,currency,original amount,original currency,category,parent,payee,location,project,notes`.
///
/// The importer reads a transfer marker from `parent`, `location`, `project` or `notes`, so the
/// marker goes into `project` and the description into `notes` (which it keeps as the payee
/// side of the rebuilt transfer description).
fn csv_row(
    date: &str,
    time: &str,
    account: &str,
    amount: &str,
    notes: &str,
    marker: &str,
) -> String {
    format!("{date},{time},{account},{amount},RUB,,,,,,,{marker},{notes}\n")
}

/// Keeps the bank's category visible in the description, since the plain (non-transfer) path
/// has no category column handling of its own.
fn category_with(category: &str, description: &str) -> String {
    let description = description.trim();
    if category.trim().is_empty() {
        return escape(description);
    }
    if description.is_empty() {
        return escape(category);
    }
    escape(&format!("{category} · {description}"))
}

/// `1234.5` -> `1234.50`, always with a `.` so the API parses it as a plain number.
fn format_amount(value: f64) -> String {
    format!("{value:.2}")
}

/// Quotes a CSV field when it contains a comma, quote or line break.
fn escape(value: &str) -> String {
    if value.contains([',', '"', '\n', '\r']) {
        format!("\"{}\"", value.replace('"', "\"\""))
    } else {
        value.to_string()
    }
}

/// Reads the PDF and parses the statement out of it.
pub fn load(path: &Path) -> Result<Statement, String> {
    let bytes = std::fs::read(path).map_err(|e| format!("cannot read {}: {e}", path.display()))?;
    if bytes.is_empty() {
        return Err(format!("{} is empty", path.display()));
    }
    if !bytes.starts_with(b"%PDF") {
        return Err(format!(
            "{} is not a PDF (expected a Sberbank statement, got {} bytes starting with {:?})",
            path.display(),
            bytes.len(),
            String::from_utf8_lossy(&bytes[..bytes.len().min(8)])
        ));
    }

    let mut pdf = Pdf::parse(&bytes)?;
    let lines = pdf.extract_lines()?;

    let mut statement = Statement {
        path: path.to_path_buf(),
        rows: Vec::new(),
        account_number: None,
        holder: None,
        period: None,
        warnings: Vec::new(),
    };

    parse_statement(&lines, &mut statement);
    if statement.rows.is_empty() {
        return Err(format!(
            "{}: no money movements found — is this a «Выписка по платёжному счёту»? \
             (the file yields {} line(s) of text)",
            path.display(),
            lines.len()
        ));
    }
    Ok(statement)
}

/// Prints what is about to be imported.
pub fn describe(statement: &Statement) -> String {
    let (income, expenses) = statement.totals();
    let mut out = format!(
        "sber statement {}: {} movement(s)",
        statement.path.display(),
        statement.rows.len()
    );
    if let Some(period) = &statement.period {
        out.push_str(&format!(", period {period}"));
    }
    if let Some(number) = &statement.account_number {
        out.push_str(&format!(", account {number}"));
    }
    if let Some(holder) = &statement.holder {
        out.push_str(&format!(", holder {holder}"));
    }
    out.push_str(&format!(
        "\n  in  {:>14}\n  out {:>14}",
        format!("+{income:.2}"),
        format!("-{expenses:.2}")
    ));
    for warning in &statement.warnings {
        out.push_str(&format!("\n  warning: {warning}"));
    }
    out
}

// ---------------------------------------------------------------- statement ---

/// Recognises a row's leading `dd.MM.YYYY` plus an optional `HH:MM` or an authorization
/// code, and collects the description lines that belong to it.
fn parse_statement(lines: &[Line], statement: &mut Statement) {
    let mut current: Option<Row> = None;

    let flush = |current: Option<Row>, statement: &mut Statement| {
        if let Some(row) = current {
            statement.rows.push(row);
        }
    };

    for (index, line) in lines.iter().enumerate() {
        let cells = line.cells();
        let joined = line.text();

        // Header facts, printed once on the first page.
        if statement.holder.is_none() {
            let value = label_value(&cells, "Владелец счёта")
                .or_else(|| label_value_below(lines, index, "Владелец счёта"));
            if let Some(value) = value {
                statement.holder = Some(value);
            }
        }
        if statement.account_number.is_none() {
            let value = label_value(&cells, "Номер счёта")
                .or_else(|| label_value_below(lines, index, "Номер счёта"));
            if let Some(value) = value {
                statement.account_number = Some(value);
            }
        }
        if statement.period.is_none() {
            if let Some(rest) = joined.replace('—', "-").split_once("За период ") {
                let period = rest.1.trim().to_string();
                if !period.is_empty() {
                    statement.period = Some(period);
                }
            }
        }

        // A movement head is a date in the leftmost cell *and* a `HH:MM` time in the
        // second one: the continuation line repeats the date but prints the six-digit
        // authorization code instead of the time.
        let head = parse_row_head(&cells).filter(|head| head.time.is_some());
        if let Some(head) = head {
            flush(current.take(), statement);

            // Columns of a movement head: `date | time | category | amount | balance`.
            // The amount is the last money cell but one — the very last one is the running
            // account balance, never the movement.
            let category = cells.get(2).cloned().unwrap_or_default();
            let money = line
                .cells_with_x()
                .iter()
                .filter_map(|(_, cell)| parse_amount(cell))
                .collect::<Vec<_>>();
            let amount = match money.len() {
                0 => parse_amount(&head.rest),
                1 => Some(money[0]),
                _ => Some(money[money.len() - 2]),
            };

            let Some(amount) = amount else {
                statement
                    .warnings
                    .push(format!("skipped '{joined}': the amount could not be read"));
                continue;
            };

            // The description of a movement is printed on the *next* line, below the
            // date; whatever else is on the head line (the category, the amounts) is
            // already captured in its own column.
            current = Some(Row {
                date: head.date,
                time: head.time,
                category,
                description: String::new(),
                amount,
            });
            continue;
        }

        // Continuation of the description of the row above: it repeats the date and
        // prints the authorization code where the head printed the time, so only the
        // cells to the right of that column belong to the description.
        if let Some(row) = current.as_mut() {
            let text = continuation_text(&cells);
            if is_description_continuation(&text) {
                if !row.description.is_empty() {
                    row.description.push(' ');
                }
                row.description.push_str(&text);
            }
        }
    }
    flush(current, statement);
}

/// The head facts of one movement, read from its first line.
struct RowHead {
    date: CivilDate,
    /// `HH:MM`; the continuation line prints the authorization code in this column.
    time: Option<String>,
    /// Everything to the right of the date column, joined.
    rest: String,
}

/// `17.11.2026 | 18:23 | Перевод СБП | 47 000,00 | 0,00` -> head facts of one movement.
fn parse_row_head(cells: &[String]) -> Option<RowHead> {
    let first = cells.first()?.trim();
    let date = CivilDate::parse_ddmmyyyy(first)?;

    // The statement prints time and authorization code in the same column; only the
    // `HH:MM` shape is a time, a bare number is the authorization code.
    let mut time = None;
    let mut rest = String::new();
    for (index, cell) in cells.iter().enumerate().skip(1) {
        let trimmed = cell.trim();
        if trimmed.is_empty() {
            continue;
        }
        if index == 1 {
            if is_time(trimmed) {
                time = Some(trimmed.to_string());
            }
            continue;
        }
        if !rest.is_empty() {
            rest.push(' ');
        }
        rest.push_str(trimmed);
    }
    Some(RowHead { date, time, rest })
}

fn is_time(cell: &str) -> bool {
    let mut parts = cell.split(':');
    let (Some(h), Some(m), None) = (parts.next(), parts.next(), parts.next()) else {
        return false;
    };
    h.len() == 2
        && m.len() == 2
        && h.chars().all(|c| c.is_ascii_digit())
        && m.chars().all(|c| c.is_ascii_digit())
}

/// Whether a line without a leading date belongs to the description above it.
///
/// Both the description and the category column can be printed on a continuation line,
/// but page footers (`Продолжение на следующей странице`, `Действителен до …`) and the
/// column captions of the repeated table header must not be swallowed.
/// The description part of a continuation line: drops the repeated date and the
/// authorization code printed in the time column.
fn continuation_text(cells: &[String]) -> String {
    let skip = if cells
        .first()
        .is_some_and(|cell| CivilDate::parse_ddmmyyyy(cell.trim()).is_some())
    {
        2
    } else {
        0
    };
    cells
        .iter()
        .skip(skip)
        .map(|cell| cell.trim())
        .filter(|cell| !cell.is_empty())
        .collect::<Vec<_>>()
        .join(" ")
}

fn is_description_continuation(text: &str) -> bool {
    let text = text.to_lowercase();
    if text.trim().is_empty() {
        return false;
    }
    const NOISE: [&str; 9] = [
        "продолжение",
        "страница",
        "выписка по",
        "дата операции",
        "описание операции",
        "сумма в валюте",
        "остаток средств",
        "действителен",
        "для проверки подлинности",
    ];
    !NOISE.iter().any(|needle| text.contains(needle))
}

/// `Владелец счёта` followed by the value on the next line.
fn label_value(cells: &[String], label: &str) -> Option<String> {
    for (index, cell) in cells.iter().enumerate() {
        if cell.trim().starts_with(label) {
            let value: String = cells[index + 1..]
                .iter()
                .map(|c| c.trim())
                .filter(|c| !c.is_empty())
                .collect::<Vec<_>>()
                .join(" ");
            if !value.is_empty() {
                return Some(value);
            }
        }
    }
    None
}

/// Reads `label` and its value when the statement prints them on separate lines.
///
/// The header block prints `Владелец счёта` and the name underneath it, in the same
/// column, so the value is the first cell of the following line that starts at the
/// label's x.
fn label_value_below(lines: &[Line], index: usize, label: &str) -> Option<String> {
    let cells = lines.get(index)?.cells_with_x();
    let (x, _) = cells.iter().find(|(_, cell)| cell.starts_with(label))?;
    let below = lines.get(index + 1)?.cells_with_x();
    let (below_x, value) = below.first()?;
    if (*below_x - x).abs() > 1.0 || value.trim().is_empty() {
        return None;
    }
    Some(value.trim().to_string())
}

/// `47 000,00` / `+47 000,00` / `-149,00` -> the signed f64. Sber prints a *bare* amount
/// for a debit and a leading `+` for a credit.
fn parse_amount(cell: &str) -> Option<f64> {
    let cleaned: String = cell
        .trim()
        .chars()
        .filter(|c| !c.is_whitespace() && *c != '\u{a0}')
        .collect();
    let (sign, digits) = match cleaned.chars().next()? {
        '+' => (1.0, &cleaned[1..]),
        '-' | '−' => (-1.0, &cleaned[1..]),
        _ => (-1.0, &cleaned[..]),
    };
    // A decimal comma, and no thousands separators left after stripping spaces.
    if !digits.contains(',') && !digits.contains('.') {
        return None;
    }
    let normalized = digits.replace(',', ".");
    if normalized.matches('.').count() > 1 || normalized.starts_with('.') {
        return None;
    }
    if !normalized.chars().all(|c| c.is_ascii_digit() || c == '.') {
        return None;
    }
    let value: f64 = normalized.parse().ok()?;
    Some(sign * value)
}

// --------------------------------------------------------------- pdf layout ---

/// One visual line of text on a page, with its cells in left-to-right order.
#[derive(Debug, Clone, PartialEq)]
pub struct Line {
    /// Cells and the x coordinate they start at.
    parts: Vec<(f64, String)>,
}

impl Line {
    pub fn cells(&self) -> Vec<String> {
        self.parts
            .iter()
            .map(|(_, text)| text.trim().to_string())
            .filter(|text| !text.is_empty())
            .collect()
    }

    pub fn cells_with_x(&self) -> Vec<(f64, String)> {
        self.parts
            .iter()
            .map(|(x, text)| (*x, text.trim().to_string()))
            .filter(|(_, text)| !text.is_empty())
            .collect()
    }

    pub fn text(&self) -> String {
        self.parts
            .iter()
            .map(|(_, text)| text.trim())
            .filter(|text| !text.is_empty())
            .collect::<Vec<_>>()
            .join(" ")
    }
}

/// Group text runs into visual lines: same baseline (within a point or two) and in
/// reading order. Columns are separated by a gap noticeably wider than a space, so the
/// cells of one line stay apart instead of running together.
fn group_lines(runs: Vec<Run>) -> Vec<Line> {
    const SAME_BASELINE: f64 = 2.5;
    const COLUMN_GAP: f64 = 12.0;

    let mut sorted = runs;
    sorted.sort_by(|a, b| {
        b.y.partial_cmp(&a.y)
            .unwrap_or(std::cmp::Ordering::Equal)
            .then(a.x.partial_cmp(&b.x).unwrap_or(std::cmp::Ordering::Equal))
    });

    let mut lines: Vec<Line> = Vec::new();
    let mut current: Vec<Run> = Vec::new();
    let mut baseline: Option<f64> = None;

    let flush = |current: &mut Vec<Run>, lines: &mut Vec<Line>| {
        if current.is_empty() {
            return;
        }
        let mut runs = std::mem::take(current);
        runs.sort_by(|a, b| a.x.partial_cmp(&b.x).unwrap_or(std::cmp::Ordering::Equal));

        let mut parts: Vec<(f64, String)> = Vec::new();
        let mut previous_end: Option<f64> = None;
        for run in runs {
            match parts.last_mut() {
                Some((_, text)) if previous_end.is_some_and(|end| run.x - end <= COLUMN_GAP) => {
                    // Same column: the PDF splits a cell whenever the font or the styling
                    // changes mid-cell, so the pieces are glued back together.
                    if !text.ends_with(' ') && !run.text.starts_with(' ') {
                        text.push(' ');
                    }
                    text.push_str(&run.text);
                }
                _ => parts.push((run.x, run.text.clone())),
            }
            previous_end = Some(run.x + run.width);
        }
        lines.push(Line { parts });
    };

    for run in sorted {
        match baseline {
            Some(base) if (run.y - base).abs() <= SAME_BASELINE => current.push(run),
            _ => {
                flush(&mut current, &mut lines);
                baseline = Some(run.y);
                current.push(run);
            }
        }
    }
    flush(&mut current, &mut lines);
    lines
}

#[derive(Debug, Clone)]
struct Run {
    x: f64,
    y: f64,
    width: f64,
    text: String,
}

// ------------------------------------------------------------------- the PDF ---

/// Minimal PDF reader: object lookup (including compressed object streams), page
/// enumeration, `/ToUnicode` CMaps and text-run extraction.
pub struct Pdf {
    bytes: Vec<u8>,
    /// Byte offset -> object number, sorted ascending, built by scanning backwards.
    offsets: Vec<(usize, u32)>,
    /// Decompressed object streams (number -> body text).
    object_streams: std::collections::HashMap<u32, Vec<u8>>,
    cmap_cache: std::collections::HashMap<u32, Cmap>,
}

impl Pdf {
    pub fn parse(bytes: &[u8]) -> Result<Self, String> {
        let mut pdf = Pdf {
            bytes: bytes.to_vec(),
            offsets: Vec::new(),
            object_streams: std::collections::HashMap::new(),
            cmap_cache: std::collections::HashMap::new(),
        };
        pdf.index_objects();
        if pdf.offsets.is_empty() {
            return Err(
                "no PDF objects found (the file may be encrypted or truncated)".to_string(),
            );
        }
        Ok(pdf)
    }

    /// Scans the whole file for `N G obj` headers and records where each object starts.
    /// A later definition (an incremental update) overwrites an earlier one, which is what
    /// the format asks for.
    fn index_objects(&mut self) {
        let mut found = std::collections::HashMap::new();
        let mut cursor = 0;
        while let Some(space) = find(&self.bytes, b" obj", cursor) {
            cursor = space + 4;

            // `N G obj`: walk back over the generation number and the object number.
            let header = self.bytes[..space].trim_ascii_end();
            let digits_start = header
                .iter()
                .rposition(|b| !b.is_ascii_digit())
                .map(|p| p + 1)
                .unwrap_or(0);
            let generation: String = header[digits_start..].iter().map(|b| *b as char).collect();
            let before_generation = &header[..digits_start];
            let after_space = before_generation.trim_ascii_end().len();
            let number_start = before_generation[..after_space]
                .iter()
                .rposition(|b| !b.is_ascii_digit())
                .map(|p| p + 1)
                .unwrap_or(0);
            let number: String = before_generation[number_start..after_space]
                .iter()
                .map(|b| *b as char)
                .collect();

            let (Ok(number), Ok(_)) = (number.parse::<u32>(), generation.parse::<u32>()) else {
                continue;
            };
            // The object must be preceded by a separator, not run into other text.
            if number_start > 0 {
                let previous = before_generation[number_start - 1];
                if !previous.is_ascii_whitespace() && previous != b'\n' {
                    continue;
                }
            }
            found.insert(number, number_start);
        }

        let mut offsets: Vec<(usize, u32)> = found.into_iter().map(|(n, o)| (o, n)).collect();
        offsets.sort_by_key(|(offset, _)| *offset);
        self.offsets = offsets;
    }

    /// Raw body of object `number` (between `obj` and `endobj`), if it is not compressed.
    fn raw_object(&self, number: u32) -> Option<&[u8]> {
        let (offset, _) = self.offsets.iter().rev().find(|(_, n)| *n == number)?;
        let start = self.bytes[*offset..].windows(3).position(|w| w == b"obj")? + *offset + 3;
        let end = find(&self.bytes, b"endobj", start).unwrap_or(self.bytes.len());
        Some(&self.bytes[start..end])
    }

    /// Body of object `number`: the plain definition when there is one, otherwise the
    /// copy inside a `/ObjStm` container.
    fn object(&mut self, number: u32) -> Option<Vec<u8>> {
        if let Some(raw) = self.raw_object(number) {
            if !contains(raw, b"/Type/ObjStm") {
                return Some(raw.to_vec());
            }
        }
        self.load_object_streams();
        self.object_streams.get(&number).cloned()
    }

    /// Decompresses every `/ObjStm` once and indexes its members.
    fn load_object_streams(&mut self) {
        if !self.object_streams.is_empty() {
            return;
        }
        let streams: Vec<u32> = self.offsets.iter().map(|(_, n)| *n).collect();
        for number in streams {
            let Some(raw) = self.raw_object(number).map(|r| r.to_vec()) else {
                continue;
            };
            if !contains(&raw, b"/ObjStm") {
                continue;
            }
            let Some(data) = decompress(&raw) else {
                continue;
            };
            let first = number_value(&raw, "/First").unwrap_or(0) as usize;
            let count = number_value(&raw, "/N").unwrap_or(0) as usize;
            if first == 0 || count == 0 || first > data.len() {
                continue;
            }
            let header = String::from_utf8_lossy(&data[..first]);
            let mut parts = header.split_whitespace();
            let mut entries = Vec::new();
            for _ in 0..count {
                let (Some(n), Some(offset)) = (parts.next(), parts.next()) else {
                    break;
                };
                let (Ok(n), Ok(offset)) = (n.parse::<u32>(), offset.parse::<usize>()) else {
                    break;
                };
                entries.push((n, first + offset));
            }
            for (index, (n, start)) in entries.iter().enumerate() {
                let end = entries
                    .get(index + 1)
                    .map(|(_, s)| *s)
                    .unwrap_or(data.len());
                self.object_streams
                    .insert(*n, data[*start..end.min(data.len())].to_vec());
            }
        }
    }

    /// Object numbers of the pages, in reading order.
    ///
    /// `/Type/Pages` and its `/Kids` are usually the only reliable source of the order: the
    /// page objects themselves can live inside an object stream, where `N 0 R` references
    /// appear in no meaningful order.
    fn pages(&mut self) -> Vec<u32> {
        let numbers: Vec<u32> = self.offsets.iter().map(|(_, n)| *n).collect();
        let mut candidates = numbers.clone();
        self.load_object_streams();
        let mut in_stream: Vec<u32> = self.object_streams.keys().copied().collect();
        in_stream.sort_unstable();
        candidates.extend(in_stream);

        for number in &candidates {
            let Some(body) = self.object(*number) else {
                continue;
            };
            if !contains(&body, b"/Type/Pages") {
                continue;
            }
            let kids: Vec<u32> = parenthesised_list(&body, b"/Kids")
                .iter()
                .filter_map(|n| n.parse::<u32>().ok())
                .collect();
            if !kids.is_empty() {
                return kids;
            }
        }

        // No usable page tree: fall back to every object that is a page and not a page tree.
        candidates
            .into_iter()
            .filter(|number| {
                self.object(*number).is_some_and(|body| {
                    contains(&body, b"/Type/Page") && !contains(&body, b"/Type/Pages")
                })
            })
            .collect()
    }

    /// All text runs of the document, page by page.
    ///
    /// Each page is grouped on its own: a header printed at the same coordinates on every
    /// page must stay one line *per page*, not be merged into a single line.
    pub fn extract_lines(&mut self) -> Result<Vec<Line>, String> {
        let mut lines = Vec::new();
        for page in self.pages() {
            let Some(body) = self.object(page) else {
                continue;
            };
            if !contains(&body, b"/Type/Page") || contains(&body, b"/Type/Pages") {
                continue;
            }
            let Some(contents) = number_value(&body, "/Contents") else {
                continue;
            };
            let Some(stream) = self.object(contents) else {
                continue;
            };
            let Some(content) = decompress(&stream) else {
                continue;
            };
            let fonts = self.page_fonts(&body);
            lines.extend(group_lines(self.runs_of(&content, &fonts)));
        }
        Ok(lines)
    }

    /// `/Font<</F1 2 0 R/F2 4 0 R>>` -> `{ "F1": 2, "F2": 4 }` for this page.
    ///
    /// The dictionary is written without spaces around the slashes, so the `/Name N 0 R`
    /// pairs are matched with a regex-free scan rather than by splitting on `/`.
    fn page_fonts(&mut self, page: &[u8]) -> std::collections::HashMap<String, u32> {
        let mut fonts = std::collections::HashMap::new();
        let Some(start) = find(page, b"/Font", 0) else {
            return fonts;
        };
        let tail = &page[start + b"/Font".len()..];
        let Some(open) = tail.iter().position(|b| *b == b'<') else {
            return fonts;
        };
        let Some(close) = tail[open..].iter().position(|b| *b == b'>') else {
            return fonts;
        };
        let dict = String::from_utf8_lossy(&tail[open + 1..open + close]);

        let mut name: Option<String> = None;
        for token in
            dict.split_terminator(|c: char| c == '/' || c == '<' || c == '>' || c.is_whitespace())
        {
            if token.is_empty() {
                continue;
            }
            if let Ok(number) = token.parse::<u32>() {
                if let Some(name) = name.take() {
                    fonts.insert(name, number);
                }
                continue;
            }
            // A font resource name (`F1`) or a keyword (`R`) — keep the name only.
            if token == "R" {
                continue;
            }
            name = Some(token.to_string());
        }
        fonts
    }

    /// Extracts the text runs of one content stream.
    fn runs_of(
        &mut self,
        content: &[u8],
        fonts: &std::collections::HashMap<String, u32>,
    ) -> Vec<Run> {
        let mut runs = Vec::new();
        // The content stream holds raw binary (glyph codes ≥ 0x80), so it is tokenized as
        // bytes: `from_utf8_lossy` would replace those bytes and shift every offset.

        let mut font = String::from("F1");
        let mut font_size = 8.0f64;
        let mut x = 0.0f64;
        let mut y = 0.0f64;
        let mut leading = 0.0f64;
        let mut stack: Vec<Token> = Vec::new();

        for token in tokenize(content) {
            match &token {
                Token::Number(_)
                | Token::String(_)
                | Token::Name(_)
                | Token::Array(_)
                | Token::ArrayStart => {
                    stack.push(token);
                    continue;
                }
                Token::Op(op) => {
                    match op.as_str() {
                        "Tf" => {
                            if let Some(Token::Number(size)) = stack.last() {
                                font_size = *size;
                            }
                            if stack.len() >= 2 {
                                if let Token::Name(name) = &stack[stack.len() - 2] {
                                    font = name.clone();
                                }
                            }
                        }
                        "Tm" => {
                            let numbers = numbers(&stack);
                            if numbers.len() >= 6 {
                                x = numbers[4];
                                y = numbers[5];
                            }
                        }
                        "Td" | "TD" => {
                            let numbers = numbers(&stack);
                            if numbers.len() >= 2 {
                                x += numbers[0];
                                y += numbers[1];
                                if op == "TD" {
                                    leading = -numbers[1];
                                }
                            }
                        }
                        "TL" => {
                            if let Some(Token::Number(value)) = stack.last() {
                                leading = *value;
                            }
                        }
                        "T*" => y -= leading,
                        "BT" => {
                            x = 0.0;
                            y = 0.0;
                        }
                        "Tj" | "'" | "\"" => {
                            if op != "Tj" {
                                y -= leading;
                            }
                            // The string is the last *string* operand: colour operators
                            // (`rg`, `g`) leave their numbers on the stack as well.
                            let raw = stack.iter().rev().find_map(|t| match t {
                                Token::String(raw) => Some(raw),
                                _ => None,
                            });
                            if let Some(raw) = raw {
                                let cmap = fonts
                                    .get(&font)
                                    .copied()
                                    .map(|n| self.cmap(n))
                                    .unwrap_or_default();
                                let decoded = cmap.decode(raw);
                                if !decoded.trim().is_empty() {
                                    let width = decoded.chars().count() as f64 * font_size * 0.5;
                                    runs.push(Run {
                                        x,
                                        y,
                                        width,
                                        text: decoded,
                                    });
                                }
                                x += width(runs.last(), font_size);
                            }
                        }
                        "TJ" => {
                            let mut assembled = String::new();
                            let mut advance = 0.0f64;
                            if let Some(Token::Array(items)) = stack.last() {
                                let cmap = fonts
                                    .get(&font)
                                    .copied()
                                    .map(|n| self.cmap(n))
                                    .unwrap_or_default();
                                for item in items {
                                    match item {
                                        Token::String(raw) => {
                                            let decoded = cmap.decode(raw);
                                            advance +=
                                                decoded.chars().count() as f64 * font_size * 0.5;
                                            assembled.push_str(&decoded);
                                        }
                                        Token::Number(shift) => {
                                            advance -= shift / 1000.0 * font_size
                                        }
                                        _ => {}
                                    }
                                }
                            }
                            if !assembled.trim().is_empty() {
                                runs.push(Run {
                                    x,
                                    y,
                                    width: advance,
                                    text: assembled,
                                });
                            }
                            x += advance;
                        }
                        _ => {}
                    }
                    stack.clear();
                }
            }
        }
        runs
    }

    /// The `/ToUnicode` map of a font object (empty when the font has none).
    fn cmap(&mut self, font: u32) -> Cmap {
        if let Some(cmap) = self.cmap_cache.get(&font) {
            return cmap.clone();
        }
        let mut cmap = Cmap::default();
        if let Some(body) = self.object(font) {
            if let Some(stream_number) = number_value(&body, "/ToUnicode") {
                if let Some(stream) = self.object(stream_number) {
                    if let Some(data) = decompress(&stream) {
                        cmap = Cmap::parse(&String::from_utf8_lossy(&data));
                    }
                }
            }
        }
        self.cmap_cache.insert(font, cmap.clone());
        cmap
    }
}

/// Glyph code -> Unicode text.
#[derive(Debug, Clone, Default)]
pub struct Cmap {
    map: std::collections::HashMap<u16, String>,
}

impl Cmap {
    /// Parses the `beginbfchar` / `beginbfrange` sections of a `/ToUnicode` CMap.
    pub fn parse(data: &str) -> Self {
        let mut map = std::collections::HashMap::new();

        // Ranges first so a later `bfchar` can override a single code, then the singles.
        // Each scan is bounded by its own `end…` keyword: the `codespacerange` block also
        // contains hex pairs and must not be read as mappings.
        let mut rest = data;
        while let Some(start) = rest.find("beginbfrange") {
            let block = &rest[start + "beginbfrange".len()..];
            let end = block.find("endbfrange").unwrap_or(block.len());
            for (from, to, value) in hex_triples(&block[..end]) {
                let Some(first) = value.first().copied() else {
                    continue;
                };
                for code in from..=to {
                    let ch = char::from_u32(first as u32 + (code - from) as u32);
                    if let Some(ch) = ch {
                        map.insert(code, ch.to_string());
                    }
                }
            }
            rest = &block[end + "endbfrange".len().min(block.len() - end)..];
        }

        let mut rest = data;
        while let Some(start) = rest.find("beginbfchar") {
            let block = &rest[start + "beginbfchar".len()..];
            let end = block.find("endbfchar").unwrap_or(block.len());
            for (code, value) in hex_pairs(&block[..end]) {
                if let Some(code) = code.first() {
                    map.insert(*code, String::from_utf16_lossy(&value));
                }
            }
            rest = &block[end + "endbfchar".len().min(block.len() - end)..];
        }

        Cmap { map }
    }

    /// Decodes a PDF string literal (already unescaped) into text.
    pub fn decode(&self, raw: &[u8]) -> String {
        let mut out = String::new();
        let mut index = 0;
        while index + 1 < raw.len() {
            let code = u16::from_be_bytes([raw[index], raw[index + 1]]);
            match self.map.get(&code) {
                Some(text) => out.push_str(text),
                // No glyph map: fall back to the raw byte, which at least keeps ASCII.
                None if code < 128 => out.push(code as u8 as char),
                None => {}
            }
            index += 2;
        }
        if index < raw.len() && raw[index] < 128 {
            out.push(raw[index] as char);
        }
        out
    }
}

// ------------------------------------------------------------- pdf utilities ---

#[allow(dead_code)]
fn width(run: Option<&Run>, font_size: f64) -> f64 {
    run.map(|r| r.width).unwrap_or(font_size * 0.5)
}

fn find(haystack: &[u8], needle: &[u8], from: usize) -> Option<usize> {
    if from >= haystack.len() {
        return None;
    }
    haystack[from..]
        .windows(needle.len())
        .position(|w| w == needle)
        .map(|p| p + from)
}

fn contains(haystack: &[u8], needle: &[u8]) -> bool {
    find(haystack, needle, 0).is_some()
}

/// Value of `/Key <number>` in an object body.
fn number_value(body: &[u8], key: &str) -> Option<u32> {
    let start = find(body, key.as_bytes(), 0)? + key.len();
    let tail = String::from_utf8_lossy(&body[start..]);
    let tail = tail.trim_start_matches(char::is_whitespace);
    let digits: String = tail.chars().take_while(|c| c.is_ascii_digit()).collect();
    digits.parse().ok()
}

/// Object numbers listed in an array, e.g. `/Kids [ 1 0 R 3 0 R ]`.
fn parenthesised_list(body: &[u8], key: &[u8]) -> Vec<String> {
    let Some(start) = find(body, key, 0).map(|p| p + key.len()) else {
        return Vec::new();
    };
    let Some(open) = body[start..].iter().position(|b| *b == b'[') else {
        return Vec::new();
    };
    let Some(close) = body[start + open..].iter().position(|b| *b == b']') else {
        return Vec::new();
    };
    let inner = String::from_utf8_lossy(&body[start + open + 1..start + open + close]);
    // `/Kids[1 0 R 13 0 R]` is written as compactly as `/Kids [1 0 R]`; scan for the
    // object numbers themselves so neither the spacing nor the `R` matters.
    let mut out = Vec::new();
    let mut rest = inner.as_ref();
    while let Some(at) = rest.find(" 0 R").or_else(|| rest.find(" 0R")) {
        let digits_start = rest[..at]
            .trim_end_matches(|c: char| !c.is_ascii_digit())
            .len();
        let number = &rest[digits_start..at];
        if !number.is_empty() && number.chars().all(|c| c.is_ascii_digit()) {
            out.push(number.to_string());
        }
        rest = &rest[at + 4.min(rest.len() - at)..];
    }
    out
}

#[derive(Debug, Clone)]
enum Token {
    Number(f64),
    String(Vec<u8>),
    Name(String),
    Array(Vec<Token>),
    /// The `[` that opens an array; `]` folds everything after it.
    ArrayStart,
    Op(String),
}

fn numbers(stack: &[Token]) -> Vec<f64> {
    stack
        .iter()
        .filter_map(|t| match t {
            Token::Number(n) => Some(*n),
            _ => None,
        })
        .collect()
}

/// Splits a content stream into PDF operators and operands.
fn tokenize(bytes: &[u8]) -> Vec<Token> {
    let mut tokens = Vec::new();
    let mut i = 0;

    while i < bytes.len() {
        let byte = bytes[i];
        match byte {
            b'%' => {
                while i < bytes.len() && bytes[i] != b'\n' {
                    i += 1;
                }
            }
            b'(' => {
                let (value, next) = read_literal(bytes, i + 1);
                tokens.push(Token::String(value));
                i = next;
            }
            b'<' if bytes.get(i + 1) == Some(&b'<') => {
                // A dictionary operand: skip it, it is never needed here.
                let mut depth = 0;
                while i < bytes.len() {
                    if bytes[i] == b'<' && bytes.get(i + 1) == Some(&b'<') {
                        depth += 1;
                        i += 2;
                        continue;
                    }
                    if bytes[i] == b'>' && bytes.get(i + 1) == Some(&b'>') {
                        depth -= 1;
                        i += 2;
                        if depth == 0 {
                            break;
                        }
                        continue;
                    }
                    i += 1;
                }
            }
            b'<' => {
                let mut value = Vec::new();
                i += 1;
                let mut half: Option<u8> = None;
                while i < bytes.len() && bytes[i] != b'>' {
                    if let Some(digit) = hex_digit(bytes[i]) {
                        match half.take() {
                            Some(high) => value.push(high << 4 | digit),
                            None => half = Some(digit),
                        }
                    }
                    i += 1;
                }
                if let Some(high) = half {
                    value.push(high << 4);
                }
                tokens.push(Token::String(value));
                i += 1;
            }
            b'[' => {
                // An explicit marker so `]` knows where the array starts, whatever the
                // array contains (nested arrays included).
                tokens.push(Token::ArrayStart);
                i += 1;
            }
            b']' => {
                // Fold every operand since the matching `[` into the array.
                let mut items = Vec::new();
                let mut closed = false;
                while let Some(token) = tokens.pop() {
                    if matches!(token, Token::ArrayStart) {
                        closed = true;
                        break;
                    }
                    items.push(token);
                }
                items.reverse();
                if closed {
                    tokens.push(Token::Array(items));
                }
                i += 1;
            }
            b'/' => {
                let start = i + 1;
                let mut end = start;
                while end < bytes.len() && !is_delimiter(bytes[end]) {
                    end += 1;
                }
                tokens.push(Token::Name(
                    String::from_utf8_lossy(&bytes[start..end]).into_owned(),
                ));
                i = end;
            }
            b' ' | b'\t' | b'\r' | b'\n' => i += 1,
            _ => {
                let start = i;
                while i < bytes.len() && !is_delimiter(bytes[i]) {
                    i += 1;
                }
                if start == i {
                    i += 1;
                    continue;
                }
                let word = &bytes[start..i];
                match std::str::from_utf8(word)
                    .ok()
                    .and_then(|w| w.parse::<f64>().ok())
                {
                    Some(number) => tokens.push(Token::Number(number)),
                    None => tokens.push(Token::Op(String::from_utf8_lossy(word).into_owned())),
                }
            }
        }
    }
    tokens
}

fn is_delimiter(byte: u8) -> bool {
    matches!(
        byte,
        b' ' | b'\t'
            | b'\r'
            | b'\n'
            | b'/'
            | b'['
            | b']'
            | b'('
            | b')'
            | b'<'
            | b'>'
            | b'{'
            | b'}'
            | b'%'
    )
}

fn hex_digit(byte: u8) -> Option<u8> {
    match byte {
        b'0'..=b'9' => Some(byte - b'0'),
        b'a'..=b'f' => Some(byte - b'a' + 10),
        b'A'..=b'F' => Some(byte - b'A' + 10),
        _ => None,
    }
}

/// Reads a `(...)` literal starting after the opening paren, honouring escapes.
fn read_literal(bytes: &[u8], mut i: usize) -> (Vec<u8>, usize) {
    let mut value = Vec::new();
    let mut depth = 1;
    while i < bytes.len() {
        match bytes[i] {
            b'\\' => {
                let next = bytes.get(i + 1).copied().unwrap_or(b' ');
                let escaped = match next {
                    b'n' => Some(b'\n'),
                    b'r' => Some(b'\r'),
                    b't' => Some(b'\t'),
                    b'b' => Some(8),
                    b'f' => Some(12),
                    _ => None,
                };
                match escaped {
                    Some(byte) => {
                        value.push(byte);
                        i += 2;
                    }
                    None if next.is_ascii_digit() => {
                        let mut octal = 0u32;
                        let mut consumed = 0;
                        while consumed < 3 {
                            match bytes.get(i + 1 + consumed) {
                                Some(b) if (b'0'..=b'7').contains(b) => {
                                    octal = octal * 8 + (b - b'0') as u32;
                                    consumed += 1;
                                }
                                _ => break,
                            }
                        }
                        value.push(octal as u8);
                        i += 1 + consumed;
                    }
                    None => {
                        value.push(next);
                        i += 2;
                    }
                }
            }
            b'(' => {
                depth += 1;
                value.push(b'(');
                i += 1;
            }
            b')' => {
                depth -= 1;
                if depth == 0 {
                    return (value, i + 1);
                }
                value.push(b')');
                i += 1;
            }
            byte => {
                value.push(byte);
                i += 1;
            }
        }
    }
    (value, i)
}

/// `<0003><0003><0020>` triples, i.e. one mapping per pair of codes.
fn hex_pairs(block: &str) -> Vec<(Vec<u16>, Vec<u16>)> {
    let mut out = Vec::new();
    let mut codes: Vec<Vec<u16>> = Vec::new();
    let mut rest = block;
    while let Some(open) = rest.find('<') {
        let Some(close) = rest[open..].find('>') else {
            break;
        };
        let hex: String = rest[open + 1..open + close]
            .chars()
            .filter(|c| c.is_ascii_hexdigit())
            .collect();
        codes.push(hex_units(&hex));
        rest = &rest[open + close + 1..];
        if codes.len() == 2 {
            out.push((codes[0].clone(), codes[1].clone()));
            codes.clear();
        }
    }
    out
}

/// `<0003><0005><0020>` ranges (contiguous code ranges, contiguous Unicode).
fn hex_triples(block: &str) -> Vec<(u16, u16, Vec<u16>)> {
    let mut out = Vec::new();
    let mut codes: Vec<Vec<u16>> = Vec::new();
    let mut rest = block;
    while let Some(open) = rest.find('<') {
        let Some(close) = rest[open..].find('>') else {
            break;
        };
        let hex: String = rest[open + 1..open + close]
            .chars()
            .filter(|c| c.is_ascii_hexdigit())
            .collect();
        codes.push(hex_units(&hex));
        rest = &rest[open + close + 1..];
        if codes.len() == 3 {
            if let (Some(from), Some(to)) = (codes[0].first(), codes[1].first()) {
                out.push((*from, *to, codes[2].clone()));
            }
            codes.clear();
        }
    }
    out
}

/// Parses a hex string into UTF-16 code units, one per four hex digits (a CMap code
/// in an `Identity-H` font is a single u16).
fn hex_units(hex: &str) -> Vec<u16> {
    let digits: Vec<u32> = hex.chars().filter_map(|c| c.to_digit(16)).collect();
    let mut units = Vec::new();
    let mut index = 0;
    while index < digits.len() {
        // Four digits make one code; a trailing odd group is padded on the right.
        let mut unit = 0u32;
        for offset in 0..4 {
            unit <<= 4;
            if let Some(digit) = digits.get(index + offset) {
                unit |= digit;
            }
        }
        units.push(unit as u16);
        index += 4;
    }
    units
}

/// Decompresses a stream body: `FlateDecode`, or as-is when it is not compressed.
fn decompress(raw: &[u8]) -> Option<Vec<u8>> {
    let start = find(raw, b"stream", 0)? + "stream".len();
    let mut body = &raw[start..];
    // The keyword is followed by CRLF or LF only.
    if body.starts_with(b"\r\n") {
        body = &body[2..];
    } else if body.starts_with(b"\n") || body.starts_with(b"\r") {
        body = &body[1..];
    }
    let end = find(body, b"endstream", 0).unwrap_or(body.len());
    let data = &body[..end];

    let header = String::from_utf8_lossy(&raw[..start]);
    if header.contains("/FlateDecode") {
        inflate(data)
    } else if header.contains("/Filter") {
        // Some other filter (LZW, ASCII85, …): not produced by the bank's generator.
        None
    } else {
        Some(data.to_vec())
    }
}

/// zlib inflate (RFC 1950/1951) — a small, dependency-free decoder.
pub fn inflate(data: &[u8]) -> Option<Vec<u8>> {
    let data = data.trim_ascii_end();
    inflate_impl(data)
}

fn inflate_impl(data: &[u8]) -> Option<Vec<u8>> {
    let mut reader = BitReader::new(data);
    let mut out = Vec::new();
    loop {
        let last = reader.bits(1)?;
        let kind = reader.bits(2)?;
        match kind {
            0 => read_stored(&mut reader, &mut out)?,
            1 => read_fixed(&mut reader, &mut out)?,
            2 => read_dynamic(&mut reader, &mut out)?,
            _ => return None,
        }
        if last == 1 {
            break;
        }
    }
    Some(out)
}

struct BitReader<'a> {
    data: &'a [u8],
    position: usize,
    bit: u32,
}

impl<'a> BitReader<'a> {
    fn new(data: &'a [u8]) -> Self {
        // Skip the two-byte zlib header when present.
        let start = if data.len() > 2
            && data[0] & 0x0f == 8
            && (data[0] as u16) << 8 | data[1] as u16 & 0x1f == 0
        {
            // also accept the common 0x78 0x9c / 0x78 0xda / 0x78 0x01 headers
            2
        } else if data.len() > 2 && (data[0] & 0x0f == 8) {
            2
        } else {
            0
        };
        Self {
            data,
            position: start,
            bit: 0,
        }
    }

    fn bits(&mut self, count: u32) -> Option<u32> {
        let mut value = 0u32;
        for i in 0..count {
            if self.position >= self.data.len() {
                return None;
            }
            let byte = self.data[self.position];
            let bit = (byte >> self.bit) & 1;
            value |= (bit as u32) << i;
            self.bit += 1;
            if self.bit == 8 {
                self.bit = 0;
                self.position += 1;
            }
        }
        Some(value)
    }

    fn align(&mut self) {
        if self.bit != 0 {
            self.bit = 0;
            self.position += 1;
        }
    }
}

fn read_stored(reader: &mut BitReader, out: &mut Vec<u8>) -> Option<()> {
    reader.align();
    let data = reader.data;
    let length =
        u16::from_le_bytes([*data.get(reader.position)?, *data.get(reader.position + 1)?]) as usize;
    let skip = 4; // LEN + NLEN
    let start = reader.position + skip;
    let end = start + length;
    if end > data.len() {
        return None;
    }
    out.extend_from_slice(&data[start..end]);
    reader.position = end;
    Some(())
}

#[derive(Clone)]
struct Huffman {
    /// (bits, code) per symbol, decoded one bit at a time.
    codes: Vec<(u32, u32)>,
}

impl Huffman {
    fn from_lengths(lengths: &[u8]) -> Option<Self> {
        let mut counts = [0u32; 16];
        for &length in lengths {
            if length > 0 {
                counts[length as usize] += 1;
            }
        }
        let mut next = [0u32; 16];
        let mut code = 0u32;
        for bits in 1..16 {
            code = (code + counts[bits - 1]) << 1;
            next[bits] = code;
        }
        let mut codes = vec![(0u32, 0u32); lengths.len()];
        for (symbol, &length) in lengths.iter().enumerate() {
            if length > 0 {
                codes[symbol] = (length as u32, next[length as usize]);
                next[length as usize] += 1;
            }
        }
        Some(Self { codes })
    }

    fn decode(&self, reader: &mut BitReader) -> Option<usize> {
        let mut code = 0u32;
        for bits in 1..16u32 {
            code = code << 1 | reader.bits(1)?;
            for (symbol, &(length, value)) in self.codes.iter().enumerate() {
                if length == bits && value == code {
                    return Some(symbol);
                }
            }
        }
        None
    }
}

fn read_fixed(reader: &mut BitReader, out: &mut Vec<u8>) -> Option<()> {
    let mut lengths = [0u8; 288];
    for (symbol, length) in lengths.iter_mut().enumerate() {
        *length = match symbol {
            0..=143 => 8,
            144..=255 => 9,
            256..=279 => 7,
            _ => 8,
        };
    }
    let literal = Huffman::from_lengths(&lengths)?;
    let distance = Huffman::from_lengths(&[5u8; 30])?;
    inflate_block(reader, out, &literal, &distance)
}

fn read_dynamic(reader: &mut BitReader, out: &mut Vec<u8>) -> Option<()> {
    let literal_count = reader.bits(5)? as usize + 257;
    let distance_count = reader.bits(5)? as usize + 1;
    let code_count = reader.bits(4)? as usize + 4;
    const ORDER: [usize; 19] = [
        16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15,
    ];
    let mut code_lengths = [0u8; 19];
    for &index in ORDER.iter().take(code_count) {
        code_lengths[index] = reader.bits(3)? as u8;
    }
    let code_tree = Huffman::from_lengths(&code_lengths)?;

    let mut lengths = vec![0u8; literal_count + distance_count];
    let mut index = 0;
    while index < lengths.len() {
        let symbol = code_tree.decode(reader)?;
        match symbol {
            0..=15 => {
                lengths[index] = symbol as u8;
                index += 1;
            }
            16 => {
                let previous = *lengths.get(index.wrapping_sub(1))?;
                let repeat = reader.bits(2)? as usize + 3;
                for _ in 0..repeat {
                    *lengths.get_mut(index)? = previous;
                    index += 1;
                }
            }
            17 => {
                let repeat = reader.bits(3)? as usize + 3;
                index += repeat;
            }
            18 => {
                let repeat = reader.bits(7)? as usize + 11;
                index += repeat;
            }
            _ => return None,
        }
    }
    let literal = Huffman::from_lengths(&lengths[..literal_count])?;
    let distance = Huffman::from_lengths(&lengths[literal_count..])?;
    inflate_block(reader, out, &literal, &distance)
}

fn inflate_block(
    reader: &mut BitReader,
    out: &mut Vec<u8>,
    literal: &Huffman,
    distance: &Huffman,
) -> Option<()> {
    const LENGTH_BASE: [u16; 29] = [
        3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115,
        131, 163, 195, 227, 258,
    ];
    const LENGTH_EXTRA: [u8; 29] = [
        0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0,
    ];
    const DIST_BASE: [u16; 30] = [
        1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537,
        2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577,
    ];
    const DIST_EXTRA: [u8; 30] = [
        0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12,
        13, 13,
    ];

    loop {
        let symbol = literal.decode(reader)?;
        match symbol {
            0..=255 => out.push(symbol as u8),
            256 => return Some(()),
            257..=285 => {
                let index = symbol - 257;
                let length = *LENGTH_BASE.get(index)? as usize
                    + reader.bits(*LENGTH_EXTRA.get(index)? as u32)? as usize;
                let distance_symbol = distance.decode(reader)?;
                let offset = *DIST_BASE.get(distance_symbol)? as usize
                    + reader.bits(*DIST_EXTRA.get(distance_symbol)? as u32)? as usize;
                if offset == 0 || offset > out.len() {
                    return None;
                }
                let start = out.len() - offset;
                for i in 0..length {
                    let byte = out[start + i];
                    out.push(byte);
                }
            }
            _ => return None,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_the_two_amount_styles() {
        // Sber prints a bare amount for a debit and a leading `+` for a credit.
        assert_eq!(parse_amount("47 000,00"), Some(-47_000.0));
        assert_eq!(parse_amount("+47 000,00"), Some(47_000.0));
        assert_eq!(parse_amount("-149,00"), Some(-149.0));
        assert_eq!(parse_amount(" 0,00 "), Some(0.0));
        // Not amounts.
        assert_eq!(parse_amount("Перевод"), None);
        assert_eq!(parse_amount("17.11.2026"), None);
        assert_eq!(parse_amount("47 000"), None);
        assert_eq!(parse_amount(""), None);
    }

    #[test]
    fn recognises_row_heads() {
        let cells = vec![
            "17.11.2026".to_string(),
            "18:23".to_string(),
            "Перевод СБП".to_string(),
        ];
        let head = parse_row_head(&cells).unwrap();
        assert_eq!(head.date.to_iso(), "2026-11-17");
        assert_eq!(head.time.as_deref(), Some("18:23"));
        assert_eq!(head.rest, "Перевод СБП");

        // The authorization code takes the time slot on the description line.
        let cells = vec![
            "17.11.2026".to_string(),
            "110576".to_string(),
            "Перевод в Gazprombank.".to_string(),
        ];
        let head = parse_row_head(&cells).unwrap();
        assert_eq!(head.time, None);
        assert!(head.rest.starts_with("Перевод в Gazprombank."));

        assert!(parse_row_head(&["not a date".to_string()]).is_none());
        assert!(parse_row_head(&[]).is_none());
    }

    #[test]
    fn continuation_lines_ignore_page_furniture() {
        let ok = |s: &str| is_description_continuation(s);
        assert!(ok("****4508"));
        assert!(ok("Операция по счету ****4508"));
        assert!(!ok("Продолжение на следующей странице"));
        assert!(!ok("Страница 2 из 7"));
        assert!(!ok("ДАТА ОПЕРАЦИИ (МСК)"));
        assert!(!ok("   "));
    }

    #[test]
    fn groups_runs_into_lines_and_columns() {
        let runs = vec![
            // A cell split in two by the PDF (font change mid-cell).
            Run {
                x: 45.0,
                y: 745.9,
                width: 20.0,
                text: "17.11.2026".into(),
            },
            Run {
                x: 102.0,
                y: 745.9,
                width: 15.0,
                text: "18:23".into(),
            },
            Run {
                x: 152.0,
                y: 745.9,
                width: 40.0,
                text: "Перевод".into(),
            },
            Run {
                x: 168.0,
                y: 745.9,
                width: 20.0,
                text: "СБП".into(),
            },
            Run {
                x: 430.0,
                y: 745.9,
                width: 30.0,
                text: "47 000,00".into(),
            },
            // The next row, one baseline lower.
            Run {
                x: 45.0,
                y: 734.9,
                width: 20.0,
                text: "17.11.2026".into(),
            },
            Run {
                x: 152.0,
                y: 734.9,
                width: 60.0,
                text: "Операция по счету".into(),
            },
        ];
        let lines = group_lines(runs);
        assert_eq!(lines.len(), 2);
        assert_eq!(
            lines[0].cells(),
            vec!["17.11.2026", "18:23", "Перевод СБП", "47 000,00"]
        );
        assert_eq!(lines[1].cells(), vec!["17.11.2026", "Операция по счету"]);
    }

    #[test]
    fn decodes_a_tounicode_cmap() {
        let cmap = Cmap::parse(
            "beginbfrange\n<0003><0003><0020>\n<0013><0014><0030>\nendbfrange\n\
             begincodespacerange\n<0000><FFFF>\nendcodespacerange\n\
             beginbfchar\n<0149><0410>\nendbfchar",
        );
        assert_eq!(cmap.decode(&[0x00, 0x03]), " ");
        assert_eq!(cmap.decode(&[0x00, 0x13]), "0");
        assert_eq!(cmap.decode(&[0x00, 0x14]), "1");
        assert_eq!(cmap.decode(&[0x01, 0x49]), "А");
        // Unknown code points are dropped rather than corrupting the text.
        assert_eq!(cmap.decode(&[0x0f, 0xff]), "");
    }

    #[test]
    fn to_csv_writes_the_api_columns() {
        let statement = Statement {
            path: PathBuf::from("x.pdf"),
            rows: vec![
                Row {
                    date: CivilDate::new(2026, 11, 17).unwrap(),
                    time: Some("18:23".into()),
                    category: "Перевод СБП".into(),
                    description: "Перевод в Gazprombank.".into(),
                    amount: -47_000.0,
                },
                Row {
                    date: CivilDate::new(2026, 11, 17).unwrap(),
                    time: Some("18:21".into()),
                    category: "Прочие операции".into(),
                    description: "Перевод из Gazprombank.".into(),
                    amount: 47_000.0,
                },
            ],
            account_number: None,
            holder: None,
            period: None,
            warnings: Vec::new(),
        };

        // Without transfers: one row per movement, on the named account.
        let csv = statement.to_csv("Sber", "Other", false);
        let lines: Vec<&str> = csv.lines().collect();
        assert_eq!(lines.len(), 3);
        assert_eq!(lines[0], CSV_HEADER);
        assert!(
            lines[1].starts_with("2026-11-17,18:23,Sber,-47000.00,RUB"),
            "{}",
            lines[1]
        );
        assert!(
            lines[2].starts_with("2026-11-17,18:21,Sber,47000.00,RUB"),
            "{}",
            lines[2]
        );

        // With transfers: two legs per movement, opposite signs, marker in `project`.
        // Money leaving the account departs from it; money arriving departs from the
        // counterpart, so both legs still read as an outgoing/incoming pair.
        let csv = statement.to_csv("Sber", "Other", true);
        let lines: Vec<&str> = csv.lines().collect();
        assert_eq!(lines.len(), 5, "{csv}");
        assert!(
            lines[1].starts_with("2026-11-17,18:23,Sber,-47000.00,RUB"),
            "{}",
            lines[1]
        );
        assert!(
            lines[2].starts_with("2026-11-17,18:23,Other,47000.00,RUB"),
            "{}",
            lines[2]
        );
        assert!(
            lines[3].starts_with("2026-11-17,18:21,Other,-47000.00,RUB"),
            "{}",
            lines[3]
        );
        assert!(
            lines[4].starts_with("2026-11-17,18:21,Sber,47000.00,RUB"),
            "{}",
            lines[4]
        );

        // Every row puts its marker in the `project` column, which is the 12th field.
        for line in &lines[1..] {
            let cells = split_csv(line);
            assert_eq!(cells.len(), 13, "{line}");
            assert!(
                cells[11] == TRANSFER_OUT || cells[11] == TRANSFER_IN,
                "project column: {:?}",
                cells[11]
            );
        }
    }

    /// Minimal RFC 4180 split, enough to assert on the columns above.
    fn split_csv(line: &str) -> Vec<String> {
        let mut cells = Vec::new();
        let mut cell = String::new();
        let mut quoted = false;
        for ch in line.chars() {
            match ch {
                '"' => quoted = !quoted,
                ',' if !quoted => {
                    cells.push(std::mem::take(&mut cell));
                }
                _ => cell.push(ch),
            }
        }
        cells.push(cell);
        cells
    }

    #[test]
    fn escapes_csv_fields() {
        assert_eq!(escape("plain"), "plain");
        assert_eq!(escape("a,b"), "\"a,b\"");
        assert_eq!(escape("say \"hi\""), "\"say \"\"hi\"\"\"");
    }

    #[test]
    fn labels_are_read_from_their_neighbour_cell() {
        let cells = vec![
            "Владелец счёта".to_string(),
            "Артюхов Михаил Юрьевич".to_string(),
        ];
        assert_eq!(
            label_value(&cells, "Владелец счёта").as_deref(),
            Some("Артюхов Михаил Юрьевич")
        );

        let cells = vec!["Номер счёта".to_string(), "40817 810 1".to_string()];
        assert_eq!(
            label_value(&cells, "Номер счёта").as_deref(),
            Some("40817 810 1")
        );
        assert_eq!(label_value(&cells, "Валюта"), None);
    }

    #[test]
    fn inflates_a_stored_block() {
        // zlib header + a stored block holding "hi", fitting in one byte is fine.
        let mut data = vec![0x78, 0x01];
        data.push(0x01); // final block, stored
        data.extend_from_slice(&2u16.to_le_bytes());
        data.extend_from_slice(&(!2u16).to_le_bytes());
        data.extend_from_slice(b"hi");
        assert_eq!(inflate(&data).as_deref(), Some(&b"hi"[..]));
    }

    /// Parses the sample statement when it is present (the repo keeps it at the root).
    fn sample_lines() -> Option<Vec<Line>> {
        let path = std::path::Path::new("../sber.pdf");
        if !path.exists() {
            return None;
        }
        let bytes = std::fs::read(path).ok()?;
        let mut pdf = Pdf::parse(&bytes).ok()?;
        pdf.extract_lines().ok()
    }

    #[test]
    fn reads_the_sample_statement() {
        let Some(lines) = sample_lines() else {
            return;
        };

        // Header facts of the first page.
        let text = lines
            .iter()
            .map(|l| l.text())
            .collect::<Vec<_>>()
            .join("\n");
        assert!(
            text.contains("Выписка по платёжному счёту"),
            "header missing"
        );
        assert!(text.contains("За период"), "period missing");
        // A page header must not be glued onto the same line of every other page.
        assert_eq!(
            lines
                .iter()
                .filter(|l| l.text() == "Выписка по платёжному счёту")
                .count(),
            1,
            "the header should be one line on the first page only"
        );

        // A movement row carries a date, a time, a category and an amount.
        let row = lines
            .iter()
            .find(|l| l.cells().first().is_some_and(|c| c == "17.11.2026"))
            .expect("a 17.11.2026 row");
        let cells = row.cells();
        assert!(cells.len() >= 3, "cells: {cells:?}");
        assert!(
            cells.iter().any(|c| parse_amount(c).is_some()),
            "cells: {cells:?}"
        );
    }

    #[test]
    fn parses_the_sample_statement_end_to_end() {
        if !std::path::Path::new("../sber.pdf").exists() {
            return;
        }
        let statement = match load(std::path::Path::new("../sber.pdf")) {
            Ok(statement) => statement,
            Err(e) => panic!("{e}"),
        };

        // The sample covers 01.07.2026 – 01.12.2026 with ~126 movements.
        assert!(
            statement.rows.len() > 100,
            "only {} movement(s) found",
            statement.rows.len()
        );
        assert!(
            statement.warnings.is_empty(),
            "unexpected warnings: {:?}",
            statement.warnings
        );
        assert_eq!(statement.period.as_deref(), Some("01.07.2026 - 01.12.2026"));
        assert_eq!(statement.holder.as_deref(), Some("Артюхов Михаил Юрьевич"));

        // Every row has a readable date, a description and a non-zero amount.
        for row in &statement.rows {
            assert!(row.amount != 0.0, "zero amount: {row:?}");
            assert!(!row.description.is_empty(), "no description: {row:?}");
            assert!(!row.category.is_empty(), "no category: {row:?}");
            let iso = row.date.to_iso();
            assert!(iso.starts_with("2026-"), "date out of range: {iso}");
        }

        // The closing balance is zero, so money in and out must match exactly.
        let (income, expenses) = statement.totals();
        assert!(
            (income - expenses).abs() < 0.01,
            "in {income} != out {expenses} on a statement that closes at 0,00"
        );
    }

    #[test]
    fn rejects_a_non_pdf() {
        let path = std::env::temp_dir().join("afina-sber-not-a-pdf.txt");
        std::fs::write(&path, b"hello").unwrap();
        let err = load(&path).unwrap_err();
        assert!(err.contains("not a PDF"), "{err}");
    }
}
