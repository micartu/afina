//
//  SberStatementParserTests.swift
//  AfinaTests
//
//  The import of a Sber statement has two steps that can be wrong without the
//  app saying so: turning the pages into lines, and reading the operations out
//  of those lines. A misread operation is money in the app the user never had,
//  so the check that matters is the one the statement itself prints at the top:
//  Пополнение and Списание have to add up to the rows that were read.
//
//  The fixture is the reference statement `sber.pdf` of the repository. It is
//  looked up in the test bundle first and next to this file second, so the
//  suite runs on a machine which only has the checkout.
//

@testable import Afina
import XCTest

final class SberStatementParserTests: XCTestCase {
    /// Пополнение / Списание of the statement
    private let declaredTotal = 6_307_477.05

    // MARK: fixture

    private func statementURL() throws -> URL {
        if let url = Bundle(for: type(of: self)).url(forResource: "sber", withExtension: "pdf") {
            return url
        }
        // `AfinaTests/` -> `ios/` -> the repository root
        var directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<3 {
            let candidate = directory.appendingPathComponent("sber.pdf")
            if FileManager.default.fileExists(atPath: candidate.path) {
                return candidate
            }
            directory = directory.deletingLastPathComponent()
        }
        throw XCTSkip("sber.pdf is not available to the test bundle")
    }

    private func statement() throws -> ParsedStatement {
        let lines = try PDFLines.lines(at: try statementURL())
        return try SberStatementParser().parse(lines: lines)
    }

    // MARK: the whole statement

    func testTheRowsAddUpToTheTotalsTheStatementDeclares() throws {
        let parsed = try statement()

        XCTAssertEqual(parsed.rows.count, 126, "an operation line was missed or counted twice")
        XCTAssertEqual(parsed.declaredIncome ?? 0, declaredTotal, accuracy: 0.01)
        XCTAssertEqual(parsed.declaredExpense ?? 0, declaredTotal, accuracy: 0.01)
        XCTAssertEqual(parsed.income, declaredTotal, accuracy: 0.01, "the income rows do not add up")
        XCTAssertEqual(parsed.expense, declaredTotal, accuracy: 0.01, "the expense rows do not add up")
        XCTAssertEqual(parsed.matchesDeclaredTotals, true, "the read rows disagree with the printed totals")
    }

    func testTheHeaderOfTheStatementIsRead() throws {
        let parsed = try statement()

        XCTAssertEqual(parsed.providerId, "sber")
        XCTAssertEqual(parsed.accountNumber, "40817 810 1 3865 0004508")
        XCTAssertEqual(parsed.accountLabel, "МИР Сберкарта •• 2744")
        XCTAssertEqual(parsed.ownerName, "Артюхов Михаил Юрьевич")
        XCTAssertEqual(parsed.currencyCode, "RUB")
        XCTAssertEqual(parsed.openingBalance ?? -1, 0, accuracy: 0.01)
        XCTAssertEqual(parsed.closingBalance ?? -1, 0, accuracy: 0.01)
        XCTAssertEqual(parsed.periodStart, SberStatementParser.date("01.07.2026"))
        XCTAssertEqual(parsed.periodEnd, SberStatementParser.date("01.12.2026"))
    }

    // MARK: single rows

    /// The statement prints the amount of a spend without a sign and marks
    /// money coming in with `+`; a parser which drops the sign turns the whole
    /// statement into a spend.
    func testAnOperationKeepsTheDirectionOfItsAmount() throws {
        let rows = try statement().rows

        let outgoing = try XCTUnwrap(rows.first {
            $0.description.hasPrefix("Перевод в Gazprombank")
        })
        XCTAssertEqual(outgoing.amount, -47_000, accuracy: 0.01)
        XCTAssertEqual(outgoing.bankCategory, "Перевод СБП")
        XCTAssertEqual(outgoing.authorizationCode, "110576")

        // the statement prints the matching incoming operation right after it,
        // and that one carries a `+`
        let index = try XCTUnwrap(rows.firstIndex { $0.id == outgoing.id })
        let incoming = rows[index + 1]
        XCTAssertEqual(incoming.amount, 47_000, accuracy: 0.01)
        XCTAssertEqual(incoming.balance ?? -1, 47_000, accuracy: 0.01)
        XCTAssertEqual(incoming.bankCategory, "Перевод СБП")
        XCTAssertEqual(incoming.authorizationCode, "647965")
        XCTAssertEqual(incoming.description, "Перевод из Gazprombank. Операция по карте ****2744")
    }

    /// A description which is too long for one line continues on the next one,
    /// which then only carries the card mask.
    func testADescriptionContinuesOnTheFollowingLine() throws {
        let rows = try statement().rows

        let row = try XCTUnwrap(rows.first {
            $0.description.hasPrefix("SBERBANK ONL@IN VKLAD-KARTA")
        })
        XCTAssertEqual(row.description, "SBERBANK ONL@IN VKLAD-KARTA. Операция по счету ****4508")
        XCTAssertEqual(row.authorizationCode, "112457")
    }

    /// The amount of a row sometimes sits in a column of its own, which puts it
    /// on a separate line of `PDFPage.string` but on the same visual line of the
    /// page; the sum of the rows catches it when it does not.
    func testTheIrregularRowIsRead() throws {
        let rows = try statement().rows

        let moment = try XCTUnwrap(SberStatementParser.dateToken("09.07.2026 06:58", timeZone: moscow))
        let sameTime = rows.filter { $0.date == moment }
        XCTAssertEqual(sameTime.count, 2, "the operations printed at 06:58 were not both read")

        let row = try XCTUnwrap(sameTime.first { $0.bankCategory == "Прочие операции" })
        XCTAssertEqual(row.amount, -2_178_005.34, accuracy: 0.01)
        XCTAssertEqual(row.description, "SBERBANK ONL@IN KARTA-VKLAD. Операция по счету ****4508")

        // the amount of the row below sits in a column of its own
        let irregular = try XCTUnwrap(sameTime.first { $0.bankCategory == "Перевод СБП" })
        XCTAssertEqual(irregular.amount, 2_178_005.34, accuracy: 0.01)
        XCTAssertEqual(irregular.description, "Газпромбанк. Операция по карте ****2744")
    }

    /// time and date of an operation are printed in Moscow time
    func testTheDateOfAnOperationIsMoscowTime() throws {
        let rows = try statement().rows
        let row = try XCTUnwrap(rows.first { $0.description.hasPrefix("Перевод в Gazprombank") })

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = moscow
        let parts = calendar.dateComponents([.day, .month, .year, .hour, .minute], from: row.date)
        XCTAssertEqual(parts.day, 17)
        XCTAssertEqual(parts.month, 11)
        XCTAssertEqual(parts.year, 2026)
        XCTAssertEqual(parts.hour, 18)
        XCTAssertEqual(parts.minute, 23)
    }

    private var moscow: TimeZone {
        TimeZone(identifier: "Europe/Moscow") ?? .current
    }

    // MARK: lines

    /// a row is a group of columns sharing their vertical position, and the
    /// columns are read left to right
    func testColumnsOfOneVisualLineAreJoined() {
        let lines = PDFLines.join([
            PDFTextSegment(page: 0, minY: 500, minX: 349, text: "6 307 477,05"),
            PDFTextSegment(page: 0, minY: 500, minX: 45, text: "Пополнение"),
            PDFTextSegment(page: 0, minY: 480, minX: 45, text: "Списание"),
        ])

        XCTAssertEqual(lines, ["Пополнение 6 307 477,05", "Списание"])
    }

    func testTheSamePositionOnAnotherPageIsAnotherLine() {
        let lines = PDFLines.join([
            PDFTextSegment(page: 0, minY: 500, minX: 45, text: "first"),
            PDFTextSegment(page: 1, minY: 500, minX: 45, text: "second"),
        ])

        XCTAssertEqual(lines, ["first", "second"])
    }

    // MARK: numbers and dates

    func testASignedAmountIsRead() {
        XCTAssertEqual(SberStatementParser.amount("+1 234,56") ?? -1, 1_234.56, accuracy: 0.01)
        XCTAssertEqual(SberStatementParser.amount("1 234,56") ?? 1, -1_234.56, accuracy: 0.01)
        XCTAssertEqual(SberStatementParser.amount("0,00") ?? -1, 0, accuracy: 0.01)
        XCTAssertNil(SberStatementParser.amount("Перевод"))
    }

    func testADateIsRead() {
        XCTAssertEqual(SberStatementParser.date("01.07.2026"), SberStatementParser.date("01.07.2026"))
        XCTAssertNil(SberStatementParser.date("За период"))
        XCTAssertEqual(
            SberStatementParser.dates(in: "За период 01.07.2026 — 01.12.2026"),
            [SberStatementParser.date("01.07.2026"), SberStatementParser.date("01.12.2026")].compactMap { $0 }
        )
    }

    // MARK: broken input

    func testAStatementWithoutOperationsIsRejected() {
        XCTAssertThrowsError(try SberStatementParser().parse(lines: ["Выписка по платёжному счёту"])) { error in
            guard case StatementImportError.noOperationsFound = error else {
                return XCTFail("an empty statement was accepted: \(error)")
            }
        }
    }

    func testAFileWhichIsNotAPDFIsRejected() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("pdf")
        try Data("not a pdf".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        XCTAssertThrowsError(try PDFLines.lines(at: url)) { error in
            guard case StatementImportError.unreadableFile = error else {
                return XCTFail("a broken file was accepted: \(error)")
            }
        }
    }
}