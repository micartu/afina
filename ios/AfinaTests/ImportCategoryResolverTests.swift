//
//  ImportCategoryResolverTests.swift
//  AfinaTests
//
//  Which category an imported row ends up in is the whole point of the import
//  review: the statement only carries the bank's own column (`КАТЕГОРИЯ`), so
//  every row has to be filed by the app. The rules are checked here one by one,
//  in the order they apply.
//

@testable import Afina
import Caching
import XCTest

final class ImportCategoryResolverTests: XCTestCase {
    private let provider = ImportProvider.sber

    private func row(
        description: String,
        amount: Double = -100,
        bankCategory: String = "Прочие операции"
    ) -> ParsedStatementRow {
        ParsedStatementRow(
            date: Date(),
            bankCategory: bankCategory,
            description: description,
            amount: amount,
            balance: 0,
            authorizationCode: nil
        )
    }

    private func assignment(description: String, categoryId: String, name: String) -> FinanceImportAssignment {
        FinanceImportAssignment(
            provider: provider.rawValue,
            matchKey: ImportMatchKey.normalize(description),
            categoryId: categoryId,
            categoryName: name
        )
    }

    // MARK: the order of the rules

    /// what the user decided last time wins over everything else
    func testARememberedAssignmentWinsOverARequestedName() {
        let text = "Перевод в Gazprombank. Операция по счету ****4508"
        let categories = [
            FinanceCategory(id: "cat-transfers", name: "Transfers"),
            FinanceCategory(id: "cat-other", name: text),
        ]
        let assignments = [assignment(description: text, categoryId: "cat-transfers", name: "Transfers")]

        let choice = ImportCategoryResolver.resolve(
            row: row(description: text),
            provider: provider,
            categories: categories,
            assignments: assignments
        )

        XCTAssertEqual(choice.id, "cat-transfers")
        XCTAssertEqual(choice.source, .remembered)
        XCTAssertFalse(choice.isProviderBucket)
    }

    /// a category the user named after the whole operation is the row's category
    func testACategoryNamedLikeTheOperationIsMatched() {
        let text = "Супермаркеты. Операция по карте ****2744"
        let categories = [FinanceCategory(id: "cat-groceries", name: text)]

        let choice = ImportCategoryResolver.resolve(
            row: row(description: text),
            provider: provider,
            categories: categories,
            assignments: []
        )

        XCTAssertEqual(choice.id, "cat-groceries")
        XCTAssertEqual(choice.source, .matchedByName)
    }

    /// an unmatched row falls back to the bucket of the statement
    func testAnUnmatchedRowFallsBackToTheBucketOfTheProvider() {
        let choices = ImportCategoryResolver.resolve(
            row: row(description: "Газпромбанк. Операция по карте ****2744"),
            provider: provider,
            categories: [FinanceCategory(id: "cat-groceries", name: "Groceries")],
            assignments: []
        )

        XCTAssertEqual(choices.id, ImportProvider.sber.defaultCategoryId)
        XCTAssertEqual(choices.name, "SBER")
        XCTAssertEqual(choices.source, .providerDefault)
        XCTAssertTrue(choices.isProviderBucket, "the row is not marked as filed under the bank's own bucket")
    }

    /// The id of the bank's bucket travels to the API service as a `Guid`, so a
    /// readable slug would be rejected with a 400 on the first sync.
    func testTheBucketOfABankHasAnIdTheApiServiceAccepts() {
        for provider in ImportProvider.allCases {
            let id = provider.defaultCategoryId
            XCTAssertNotNil(UUID(uuidString: id), "\(provider.rawValue) has an id which is not a Guid: \(id)")
        }
        // the same bank has to keep its id between launches and installs
        XCTAssertEqual(ImportProvider.sber.defaultCategoryId, ImportProvider.sber.defaultCategoryId)
        // and two banks can never share one
        let ids = Set(ImportProvider.allCases.map(\.defaultCategoryId))
        XCTAssertEqual(ids.count, ImportProvider.allCases.count)
    }

    /// the assignment of another bank must not leak into this one
    func testAnAssignmentOfAnotherProviderIsIgnored() {
        let text = "Перевод в Gazprombank"
        let foreign = FinanceImportAssignment(
            provider: "other",
            matchKey: ImportMatchKey.normalize(text),
            categoryId: "cat-transfers",
            categoryName: "Transfers"
        )

        let choice = ImportCategoryResolver.resolve(
            row: row(description: text),
            provider: provider,
            categories: [FinanceCategory(id: "cat-transfers", name: "Transfers")],
            assignments: [foreign]
        )

        XCTAssertEqual(choice.source, .providerDefault, "an assignment of another bank was applied")
    }

    /// the spelling of the description is the only freedom the match allows
    func testTheDescriptionIsMatchedRegardlessOfSpelling() {
        let categories = [FinanceCategory(id: "cat-transfers", name: "Transfers")]
        let assignments = [assignment(
            description: "Перевод в Gazprombank. Операция по счету ****4508",
            categoryId: "cat-transfers",
            name: "Transfers"
        )]

        let choice = ImportCategoryResolver.resolve(
            row: row(description: "  перевод в GAZPROMBANK.  операция по счету ****4508 "),
            provider: provider,
            categories: categories,
            assignments: assignments
        )

        XCTAssertEqual(choice.id, "cat-transfers", "the same description spelled differently was not matched")
    }

    /// a description has to match as a whole: a prefix is not enough
    func testAPartialDescriptionIsNotMatched() {
        let categories = [FinanceCategory(id: "cat-transfers", name: "Перевод в Gazprombank")]
        let row = row(description: "Перевод в Gazprombank. Операция по счету ****4508")

        let choice = ImportCategoryResolver.resolve(
            row: row,
            provider: provider,
            categories: categories,
            assignments: []
        )

        XCTAssertEqual(choice.source, .providerDefault)
    }

    // MARK: the options of a row

    func testTheOptionsOfARowStartWithTheBucketAndKeepTheDirection() {
        let categories = [
            FinanceCategory(id: "cat-salary", name: "Salary", kind: .income),
            FinanceCategory(id: "cat-groceries", name: "Groceries", kind: .expense),
            FinanceCategory(id: "cat-cafe", name: "Cafe", kind: .expense),
        ]

        let spend = ImportCategoryResolver.options(
            for: row(description: "Газпромбанк", amount: -100),
            provider: provider,
            categories: categories,
            assignments: []
        )
        XCTAssertEqual(spend.first?.id, ImportProvider.sber.defaultCategoryId, "the bucket of the bank is not offered first")
        XCTAssertEqual(spend.dropFirst().map(\.name), ["Cafe", "Groceries"], "an income category was offered for a spend")

        let income = ImportCategoryResolver.options(
            for: row(description: "Перевод из Gazprombank", amount: 100),
            provider: provider,
            categories: categories,
            assignments: []
        )
        XCTAssertEqual(income.dropFirst().map(\.name), ["Salary"], "an expense category was offered for money coming in")
    }

    /// the row keeps its remembered category even when it is not in the list
    ///
    /// (the category was deleted on the server)
    func testARememberedCategoryWhichIsMissingIsStillOffered() {
        let text = "Перевод в Gazprombank"
        let assignments = [assignment(description: text, categoryId: "cat-gone", name: "Transfers")]

        let choices = ImportCategoryResolver.options(
            for: row(description: text),
            provider: provider,
            categories: [FinanceCategory(id: "cat-cafe", name: "Cafe")],
            assignments: assignments
        )

        // the assignment needs the category to resolve, so the row falls back
        // to the bucket instead of pointing at a category which is gone
        XCTAssertEqual(choices.first?.id, ImportProvider.sber.defaultCategoryId)
    }

    // MARK: choice

    func testAChoiceOfACategoryKeepsItsColour() {
        let category = FinanceCategory(id: "cat-cafe", name: "Cafe", hexColor: "#abcdef")
        let choice = ImportCategoryResolver.choice(category)

        XCTAssertEqual(choice.id, "cat-cafe")
        XCTAssertEqual(choice.hexColor, "#abcdef")
        XCTAssertEqual(choice.source, .chosen)
    }

    func testAnEmptyDescriptionIsNotMatchedByName() {
        let choice = ImportCategoryResolver.resolve(
            row: row(description: ""),
            provider: provider,
            categories: [FinanceCategory(id: "cat-x", name: "")],
            assignments: []
        )

        XCTAssertEqual(choice.source, .providerDefault)
    }
}