//
//  SberStatementParser.swift
//  Afina
//
//  Reads a Sber statement ("Выписка по платёжному счёту").
//
//  The layout, in the order the pages repeat it:
//
//  ```
//  Владелец счёта <name>                 Номер счёта 40817 810 1 3865 0004508
//  Валюта Российский рубль               Остаток на 01.07.2026 0,00
//  Пополнение 6 307 477,05               Списание 6 307 477,05
//  Расшифровка операций
//  ДАТА ОПЕРАЦИИ (МСК) | КАТЕГОРИЯ | СУММА | ОСТАТОК
//  17.11.2026 18:23 Перевод СБП 47 000,00 0,00
//  17.11.2026 110576 Перевод в Gazprombank. Операция по счету ****4508
//  ```
//
//  So one operation is two lines: the operation line (date, time, the bank's
//  category, the amount and the balance) and a processing line (the
//  authorization code and the operation description). Long descriptions
//  continue on the next line, which then only carries the card mask.
//

import Foundation

struct SberStatementParser {
    static let providerId = "sber"

    /// the statements are printed in Moscow time
    private let timeZone: TimeZone

    init(timeZone: TimeZone = TimeZone(identifier: "Europe/Moscow") ?? .current) {
        self.timeZone = timeZone
    }

    // MARK: parsing

    func parse(lines: [String]) throws -> ParsedStatement {
        var statement = ParsedStatement(
            providerId: Self.providerId,
            accountLabel: "",
            accountNumber: nil,
            ownerName: nil,
            currencyCode: "RUB",
            periodStart: nil,
            periodEnd: nil,
            openingBalance: nil,
            closingBalance: nil,
            declaredIncome: nil,
            declaredExpense: nil,
            rows: []
        )

        var ownerPending = false
        var rows = [ParsedStatementRow]()

        for line in lines {
            let line = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }

            if let row = Self.operationLine(line, timeZone: timeZone) {
                rows.append(row)
                continue
            }

            if !rows.isEmpty, let (code, text) = Self.processingLine(line) {
                rows[rows.count - 1].authorizationCode = code
                rows[rows.count - 1].description = Self.appending(text, to: rows[rows.count - 1].description)
                continue
            }

            if !rows.isEmpty, line.hasPrefix("****") {
                rows[rows.count - 1].description = Self.appending(line, to: rows[rows.count - 1].description)
                continue
            }

            // the name of the owner sits on the line below its label
            if ownerPending {
                statement.ownerName = line
                ownerPending = false
                continue
            }
            if line.hasPrefix(Self.ownerLabel) {
                ownerPending = true
                continue
            }

            Self.readHeader(line, into: &statement)        }

        statement.rows = rows
        if statement.accountLabel.isEmpty {
            statement.accountLabel = statement.accountNumber.map { "•• " + String($0.suffix(4)) } ?? ""
        }
        guard !rows.isEmpty else { throw StatementImportError.noOperationsFound }
        return statement
    }

    // MARK: header

    private static let ownerLabel = "Владелец счёта"

    private static func readHeader(_ line: String, into statement: inout ParsedStatement) {
        // a header line can carry two fields: the currency and the closing
        // balance are printed side by side, so every field is tried
        if let value = Self.value(of: "Номер счёта", in: line) {
            statement.accountNumber = value
        }
        if let value = Self.value(of: "Карты, привязанные к счёту", in: line) {
            statement.accountLabel = value
        }
        if let value = Self.value(of: "Валюта", in: line) {
            statement.currencyCode = Self.currencyCode(for: value)
        }
        if let value = Self.value(of: "Пополнение", in: line), let sum = Self.amount(value) {
            statement.declaredIncome = abs(sum)
        }
        if let value = Self.value(of: "Списание", in: line), let sum = Self.amount(value) {
            statement.declaredExpense = abs(sum)
        }
        if line.hasPrefix("Остаток на"),
           let range = Self.numberRanges(in: line).last,
           let balance = Self.plainAmount(String(line[range])) {
            // the first "Остаток на" of the document is the balance the period
            // opens with, the last one is the balance it closes with
            if statement.openingBalance == nil {
                statement.openingBalance = balance
            }
            statement.closingBalance = balance
        }
        if line.hasPrefix("За период") {
            let dates = Self.dates(in: line)
            statement.periodStart = dates.first
            statement.periodEnd = dates.count > 1 ? dates[1] : nil
        }
        if let range = line.range(of: "Дата открытия счёта") {
            statement.periodStart = statement.periodStart ?? Self.date(String(line[range.upperBound...]))
        }
    }

    /// `Номер счёта 40817 810 1 3865 0004508` -> the part after the label
    private static func value(of label: String, in line: String) -> String? {
        guard let range = line.range(of: label) else { return nil }
        let value = line[range.upperBound...].trimmingCharacters(in: .whitespaces)
        return value.isEmpty ? nil : value
    }

    private static func currencyCode(for value: String) -> String {
        let lowered = value.lowercased()
        if lowered.contains("рубл") { return "RUB" }
        if lowered.contains("доллар") { return "USD" }
        if lowered.contains("евро") { return "EUR" }
        if lowered.contains("тенге") { return "KZT" }
        // an unknown currency is kept as the statement prints it
        return value.isEmpty ? "RUB" : value
    }

    // MARK: operations

    /// `17.11.2026 18:23 Перевод СБП 47 000,00 0,00`
    static func operationLine(_ line: String, timeZone: TimeZone) -> ParsedStatementRow? {
        let parts = line.split(separator: " ", omittingEmptySubsequences: true)
        guard parts.count > 4 else { return nil }
        // the second column of an operation line is the time, of a processing
        // line it is the authorization code
        let time = String(parts[1])
        guard time.contains(":"), time.count == 5 else { return nil }
        guard let date = dateToken(String(parts[0]) + " " + time, timeZone: timeZone) else { return nil }

        let numbers = Self.numberRanges(in: line)
        guard numbers.count >= 2 else { return nil }
        let balanceRange = numbers[numbers.count - 1]
        let amountRange = numbers[numbers.count - 2]
        guard let sum = amount(String(line[amountRange])) else { return nil }
        // a balance is never printed with a sign: it is the state of the
        // account, not money moving, so it is read as a plain number
        guard let balance = plainAmount(String(line[balanceRange])) else { return nil }

        // everything between the time and the amount is the bank's category
        guard let timeEnd = line.range(of: time) else { return nil }
        let category = line[timeEnd.upperBound..<amountRange.lowerBound]
            .trimmingCharacters(in: .whitespaces)

        return ParsedStatementRow(
            date: date,
            bankCategory: category,
            description: "",
            amount: sum,
            balance: balance,
            authorizationCode: nil
        )
    }

    /// `17.11.2026 110576 Перевод в Gazprombank. Операция по счету ****4508`
    static func processingLine(_ line: String) -> (code: String, text: String)? {
        let parts = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
        guard parts.count == 3,
              Self.date(String(parts[0])) != nil
        else { return nil }
        let code = String(parts[1])
        // an operation line has the time in the second column, a processing
        // line has the authorization code
        guard !code.contains(":") else { return nil }
        return (code, String(parts[2]))
    }

    // MARK: numbers

    /// `1 234,56` / `+1 234,56` / `0,00` -> a signed number; a missing sign is
    /// a spend, which is what a statement prints for money leaving the account
    static func amount(_ text: String) -> Double? {
        var value = text
            .replacingOccurrences(of: "\u{00a0}", with: " ")
            .replacingOccurrences(of: " ", with: "")
            .trimmingCharacters(in: .whitespaces)
        var sign = -1.0
        if value.hasPrefix("+") {
            sign = 1
            value.removeFirst()
        } else if value.hasPrefix("-") {
            sign = -1
            value.removeFirst()
        }
        // a "+" is what marks money coming in, anything else is money going out
        guard !value.isEmpty else { return nil }
        let normalized = value.replacingOccurrences(of: ",", with: ".")
        guard let magnitude = Double(normalized) else { return nil }
        // `0,00` stays zero: a balance is not a spend
        return magnitude == 0 ? 0 : sign * magnitude
    }

    /// `47 000,00` -> the number it spells, sign kept when the text has one
    static func plainAmount(_ text: String) -> Double? {
        let value = text
            .replacingOccurrences(of: "\u{00a0}", with: " ")
            .replacingOccurrences(of: " ", with: "")
            .trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: ",", with: ".")
        guard !value.isEmpty else { return nil }
        return Double(value)
    }

    /// the ranges of the `1 234,56` shaped numbers of a line, sign included
    ///
    /// Dates (`17.11.2026`) and times (`18:23`) are not money, so their digits
    /// are hidden before the scan: without that the `2026` of a date runs into
    /// the amount printed after it.
    private static func numberRanges(in line: String) -> [Range<String.Index>] {
        let characters = Array(line)
        let hidden = hiddenDigits(characters)
        var result = [Range<String.Index>]()
        var index = 0

        while index < characters.count {
            guard !hidden[index],
                  characters[index].isNumber || characters[index] == "+" || characters[index] == "-"
            else {
                index += 1
                continue
            }

            var end = index
            // the sign belongs to the number but is not a digit
            if characters[end] == "+" || characters[end] == "-" {
                end += 1
            }
            var sawComma = false
            while end < characters.count, !hidden[end] {
                let character = characters[end]
                if character.isNumber {
                    end += 1
                } else if character == "," {
                    sawComma = true
                    end += 1
                } else if character == " " || character == "\u{00a0}" {
                    // a space only separates thousands inside a number
                    let next = end + 1
                    guard next < characters.count, !hidden[next], characters[next].isNumber, !sawComma else { break }
                    end = next
                } else {
                    break
                }
            }

            let start = line.index(line.startIndex, offsetBy: index)
            let stop = line.index(line.startIndex, offsetBy: end)
            // only the money of a statement has a decimal part
            if line[start..<stop].contains(",") {
                result.append(start..<stop)
            }
            index = end > index ? end : index + 1
        }
        return result
    }

    /// which characters of a line belong to a date or a time
    private static func hiddenDigits(_ characters: [Character]) -> [Bool] {
        var hidden = [Bool](repeating: false, count: characters.count)
        var index = 0
        while index < characters.count {
            var end = index
            while end < characters.count, characters[end] != " " {
                end += 1
            }
            let parts = String(characters[index..<end]).split(whereSeparator: { $0 == "." || $0 == ":" })
            let isDate = parts.count == 3 && parts.map(\.count) == [2, 2, 4]
            let isTime = parts.count == 2 && parts.map(\.count) == [2, 2]
            if (isDate || isTime), parts.allSatisfy({ $0.allSatisfy(\.isNumber) }) {
                for position in index..<end where hidden[position] == false {
                    hidden[position] = true
                }
            }
            index = end + 1
        }
        return hidden
    }

    // MARK: dates

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "dd.MM.yyyy"
        return formatter
    }()

    private static let dateTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "dd.MM.yyyy HH:mm"
        return formatter
    }()

    static func date(_ text: String) -> Date? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard trimmed.count >= 10 else { return nil }
        return dateFormatter.date(from: String(trimmed.prefix(10)))
    }

    static func dateToken(_ text: String, timeZone: TimeZone) -> Date? {
        let formatter = dateTimeFormatter
        formatter.timeZone = timeZone
        return formatter.date(from: text)
    }

    /// every `dd.MM.yyyy` of a line, in order
    static func dates(in line: String) -> [Date] {
        line.split(separator: " ")
            .compactMap { dateFormatter.date(from: String($0)) }
    }

    // MARK: helpers

    private static func appending(_ text: String, to description: String) -> String {
        description.isEmpty ? text : description + " " + text
    }
}