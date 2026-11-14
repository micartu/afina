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
}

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
    })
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

/// Prints the upload that is about to happen.
pub fn describe(doc: &CsvDocument) -> String {
    format!(
        "importing {} ({} data row(s), columns: {})",
        doc.path.display(),
        doc.data_rows,
        doc.columns.join(", ")
    )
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
