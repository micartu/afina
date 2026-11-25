//! `afina --import <file.csv>` — uploads a bank CSV export to `POST /api/transactions/import`.
//!
//! The API owns the authoritative parsing (see `AfinApp.ApiService/Features/Transactions/
//! TransactionCsvParser.cs`), so this module does not re-implement the importer. It only
//! performs a cheap local pre-flight so obvious mistakes (wrong file, empty file, missing
//! `date`/`account`/`amount` header) are reported instantly instead of after a large upload,
//! and then presents the API's answer in a readable form.
//!
//! The document is sent verbatim as `{"csv": "..."}` JSON — the same request the web
//! frontend sends — because the server re-parses ragged rows itself and normalising them
//! locally could change what gets imported.

use std::path::{Path, PathBuf};

use crate::api::ImportResult;

/// Column names the API insists on (case/space insensitive).
const REQUIRED_COLUMNS: [&str; 3] = ["date", "account", "amount"];

/// A validated CSV document ready to be uploaded.
#[derive(Debug)]
pub struct CsvDocument {
    pub path: PathBuf,
    pub text: String,
    /// Data rows detected by the local pre-flight (the API is the authority).
    pub data_rows: usize,
    pub columns: Vec<String>,
    /// Pre-flight observations about transfer legs, e.g. an unpaired leg. Purely advisory:
    /// the API decides what is actually imported.
    pub warnings: Vec<String>,
}

/// Columns the pre-flight needs by name.
const DATE_COLUMN: &str = "date";
const AMOUNT_COLUMN: &str = "amount";

/// Transfer markers as the bank writes them.
const TRANSFER_IN: &str = "Transfer In";
const TRANSFER_OUT: &str = "Transfer Out";

/// Largest difference between the two value dates of one transfer, in days. Mirrors
/// `TransactionImportBuilder.TransferPairWindowDays` on the API side; only used to report
/// legs the API will not be able to pair.
const TRANSFER_PAIR_WINDOW_DAYS: i64 = 180;

/// Reads and sanity-checks the CSV before uploading it.
pub fn load(path: &Path) -> Result<CsvDocument, String> {
    let bytes = std::fs::read(path).map_err(|e| format!("cannot read {}: {e}", path.display()))?;

    if bytes.is_empty() {
        return Err(format!("{} is empty", path.display()));
    }

    // Exports come from Excel as often as from the bank; tolerate a UTF-8 BOM and
    // Windows line endings, but hand the text to the API without the BOM.
    let text = String::from_utf8_lossy(strip_bom(&bytes)).into_owned();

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
        warnings: transfer_warnings(
            &lines[header_index + 1..],
            header_index + 2,
            &lowered,
        ),
    })
}

/// Looks for transfer legs the API will not be able to pair up.
///
/// The two legs of a transfer carry no implicit order: the export writes the incoming leg
/// before the outgoing one as often as the reverse, so this scan must not rely on adjacency
/// either — each leg is matched against its counterpart anywhere in the file, by amount and a
/// date window (see `IsMirrorLeg` in `TransactionImportBuilder.cs`).
/// `first_line` is the file line number of `data_lines[0]`; `columns` are the normalized header
/// names, used to read the amount from the money column rather than guessing.
fn transfer_warnings(data_lines: &[&str], first_line: usize, columns: &[String]) -> Vec<String> {
    // A transfer leg is recognised by its marker, but which side it is on comes from the sign of
    // its amount — exactly as the API pairs them. The file is maintained by hand, so a row can be
    // marked 'Transfer In' while carrying a negative amount; bucketing by the marker would then
    // report a phantom mismatch that the API does not actually have.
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
        // Only the money column carries the amount; scanning every cell would happily read the
        // time of day (`08:08`) as a number.
        let signed = cell(AMOUNT_COLUMN)
            .and_then(|cell| parse_amount(cell))
            .unwrap_or(0.0);
        let date = cell(DATE_COLUMN)
            .and_then(|cell| crate::api::transaction_day(cell.trim()))
            .map(|d| d.to_iso());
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

struct Leg {
    line: usize,
    amount: f64,
    date: Option<String>,
}

impl Leg {
    /// Same magnitude, and value dates within the window the API accepts. A leg whose date
    /// could not be read is not reported — the API reports it as an invalid row instead.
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

/// Very small amount parser for the pre-flight only: the API re-parses the file authoritatively.
fn parse_amount(cell: &str) -> Option<f64> {
    let cleaned: String = cell
        .trim()
        .chars()
        .filter(|c| !c.is_whitespace() && *c != '\u{a0}' && *c != ',')
        .collect();
    cleaned.parse().ok()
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

/// Whole days between two ISO dates (`YYYY-MM-DD`); `i64::MAX` when they cannot be parsed.
fn days_between(a: &str, b: &str) -> i64 {
    match (crate::api::transaction_day(a), crate::api::transaction_day(b)) {
        (Some(x), Some(y)) => (x.to_unix_days() - y.to_unix_days()).abs(),
        _ => i64::MAX,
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

/// Mirrors `TransactionCsvParser.LooksLikeHeader`: a row naming both `date` and `amount`.
fn looks_like_header(line: &str) -> bool {
    let cells = split_line(line);
    if cells.len() < 3 {
        return false;
    }
    let names: Vec<String> = cells.iter().map(|c| normalize(c)).collect();
    names.iter().any(|c| c == "date") && names.iter().any(|c| c == "amount")
}

/// RFC4180-ish splitter (quoted fields, `""` escapes) — same rules as the server's.
fn split_line(line: &str) -> Vec<String> {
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

/// Prints the upload that is about to happen, including pre-flight warnings.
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

/// Human-readable summary of the API's answer.
pub fn render(result: &ImportResult) -> String {
    let mut out = String::new();
    out.push_str(&format!(
        "imported {} transaction(s) ({} of them paired transfers), {} skipped as duplicates\n",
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
        // The raw text is uploaded unchanged.
        assert!(doc.text.starts_with("date,time,account"));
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
        // BOM stripped from the text handed to the API.
        assert!(!doc.text.starts_with('\u{feff}'));
    }

    #[test]
    fn reports_missing_columns() {
        // Three cells so it is recognised as a header, but `account` is absent — the API
        // would answer 400 for this, so the pre-flight catches it first.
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
        // Escaped quotes only exist inside a quoted field, as in RFC4180.
        // `"d""e"` is one quoted field containing `d"e`.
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
        // `2099` (a date spelled without dashes, as some exports write it) parses as a number;
        // so does `08:08` in the time column. Only the money column counts.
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
        // The order the bank actually writes: incoming leg, then outgoing leg.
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
        // The reverse order of the same pair must be just as acceptable.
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
        // The two legs of one transfer are exported per account, so they can be pages apart.
        let path = write_temp(
            "far-apart.csv",
            format!(
                "{HEADER}\n\
                 2026-11-01,10:00,Credit,-10.00,RUB,,,Food,,x,A,B\n\
                 2026-11-02,10:00,Credit,-20.00,RUB,,,Food,,x,C,D\n\
                 2026-11-03,10:00,Alpha,500.00,RUB,,,,,,Transfer In,No project,\n\
                 2026-11-04,10:00,Credit,-30.00,RUB,,,Food,,x,E,F\n\
                 2026-11-05,10:00,Sber,-500.00,RUB,,,,,,Transfer Out,No project,\n"
            )
            .as_bytes(),
        );
        let doc = load(&path).unwrap();
        assert!(doc.warnings.is_empty(), "{:?}", doc.warnings);
    }

    #[test]
    fn warns_about_an_unpaired_transfer_leg() {
        let path = write_temp(
            "unpaired.csv",
            format!("{HEADER}\n2026-11-01,10:00,Sovok,-500.00,RUB,,,,,,Transfer Out,No project,\n").as_bytes(),
        );
        let doc = load(&path).unwrap();
        assert_eq!(doc.warnings.len(), 1);
        assert!(doc.warnings[0].contains("500"), "{:?}", doc.warnings);
        // The warning is surfaced to the user.
        assert!(describe(&doc).contains("warning:"));
    }

    #[test]
    fn no_warning_when_a_leg_is_mislabelled_but_the_signs_pair() {
        // Both legs are marked 'Transfer In', but the amounts say money left Bar and reached
        // Alpha. The API pairs by sign, so the pre-flight must not warn.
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
        let mut errors: Vec<String> = (1..=25).map(|i| format!("Line {i}: bad")).collect();
        errors.truncate(25);
        let result = ImportResult {
            imported: 10,
            skipped: 2,
            transfers: 3,
            errors,
        };
        let text = render(&result);
        assert!(text.contains("imported 10 transaction(s)"));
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
