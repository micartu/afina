//! Minimal civil-date helpers (proleptic Gregorian, UTC) so the CLI does not need
//! a chrono/time dependency. Dates are treated as calendar days only.

use std::time::{SystemTime, UNIX_EPOCH};

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord)]
pub struct CivilDate {
    pub year: i64,
    pub month: u32,
    pub day: u32,
}

impl CivilDate {
    pub fn new(year: i64, month: u32, day: u32) -> Option<Self> {
        if !(1..=12).contains(&month) || day < 1 || day > days_in_month(year, month) {
            return None;
        }
        Some(Self { year, month, day })
    }

    /// Today's date in UTC.
    pub fn today() -> Self {
        let secs = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .map(|d| d.as_secs() as i64)
            .unwrap_or(0);
        Self::from_unix_days(secs.div_euclid(86_400))
    }

    pub fn first_of_month(&self) -> Self {
        Self {
            year: self.year,
            month: self.month,
            day: 1,
        }
    }

    /// Days since 1970-01-01 (may be negative).
    #[allow(dead_code, clippy::wrong_self_convention)]
    pub fn to_unix_days(self) -> i64 {
        let y = if self.month <= 2 {
            self.year - 1
        } else {
            self.year
        };
        let era = if y >= 0 { y } else { y - 399 } / 400;
        let yoe = y - era * 400; // [0, 399]
        let mp = (self.month as i64 + 9) % 12; // March = 0
        let doy = (153 * mp + 2) / 5 + self.day as i64 - 1; // [0, 365]
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy; // [0, 146096]
        era * 146_097 + doe - 719_468
    }

    pub fn from_unix_days(days: i64) -> Self {
        let z = days + 719_468;
        let era = if z >= 0 { z } else { z - 146_096 } / 146_097;
        let doe = z - era * 146_097; // [0, 146096]
        let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365; // [0, 399]
        let y = yoe + era * 400;
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100); // [0, 365]
        let mp = (5 * doy + 2) / 153; // [0, 11]
        let day = (doy - (153 * mp + 2) / 5 + 1) as u32;
        let month = if mp < 10 { mp + 3 } else { mp - 9 } as u32;
        Self {
            year: if month <= 2 { y + 1 } else { y },
            month,
            day,
        }
    }

    /// Parses `dd.MM.YYYY`. Returns `None` for malformed or impossible dates.
    pub fn parse_ddmmyyyy(s: &str) -> Option<Self> {
        let s = s.trim();
        let mut parts = s.split('.');
        let day: u32 = parts.next()?.trim().parse().ok()?;
        let month: u32 = parts.next()?.trim().parse().ok()?;
        let year: i64 = parts.next()?.trim().parse().ok()?;
        if parts.next().is_some() {
            return None;
        }
        Self::new(year, month, day)
    }

    /// `YYYY-MM-DD` — the wire format the .NET DateTime binder accepts.
    #[allow(dead_code)]
    pub fn to_iso(self) -> String {
        format!("{:04}-{:02}-{:02}", self.year, self.month, self.day)
    }

    /// `dd.MM.YYYY` — the format the CLI accepts on the command line.
    pub fn to_ddmmyyyy(self) -> String {
        format!("{:02}.{:02}.{:04}", self.day, self.month, self.year)
    }
}

impl std::fmt::Display for CivilDate {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(&self.to_ddmmyyyy())
    }
}

fn is_leap(year: i64) -> bool {
    (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
}

fn days_in_month(year: i64, month: u32) -> u32 {
    match month {
        1 | 3 | 5 | 7 | 8 | 10 | 12 => 31,
        4 | 6 | 9 | 11 => 30,
        2 if is_leap(year) => 29,
        2 => 28,
        _ => 0,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn roundtrip_unix_days() {
        for days in [-40_000i64, -1, 0, 1, 20_000, 100_000] {
            assert_eq!(CivilDate::from_unix_days(days).to_unix_days(), days);
        }
        assert_eq!(CivilDate::from_unix_days(0).to_iso(), "1970-01-01");
    }

    #[test]
    fn parses_and_formats() {
        let d = CivilDate::parse_ddmmyyyy("01.03.2024").unwrap();
        assert_eq!(d.to_iso(), "2024-03-01");
        assert_eq!(d.to_ddmmyyyy(), "01.03.2024");
        assert_eq!(d.first_of_month().to_iso(), "2024-03-01");
        assert!(CivilDate::parse_ddmmyyyy("29.02.2024").is_some());
        assert!(CivilDate::parse_ddmmyyyy("29.02.2023").is_none());
        assert!(CivilDate::parse_ddmmyyyy("2024-03-01").is_none());
        assert!(CivilDate::parse_ddmmyyyy("1.3.2024.1").is_none());
    }
}
