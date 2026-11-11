using AfinApp.ApiService.Features.Transactions;
using AfinApp.Data.Entities;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Transactions;

public class TransactionImportBuilderTests
{
    private readonly Guid _familyId = Guid.NewGuid();

    private static TransactionImportBuilder EmptyBuilder() =>
        new([], [], []);

    [Fact]
    public void Build_SampleFile_CreatesExpectedTransactions()
    {
        var doc = TransactionCsvParser.Parse(TestCsv.Sample);

        var builder = EmptyBuilder();
        var result = builder.Build(_familyId, doc.Rows);

        result.Errors.ShouldBeEmpty();
        // 28 rows: 3 transfer pairs collapse into 3 transactions → 28 - 3 = 25
        result.Imported.ShouldBe(25);
        result.Transfers.ShouldBe(3);
        result.Skipped.ShouldBe(0);
        builder.Transactions.Count.ShouldBe(25);
    }

    [Fact]
    public void Build_PairsTransferLegsIntoOneTransaction()
    {
        var doc = TransactionCsvParser.Parse(TestCsv.Sample);
        var builder = EmptyBuilder();

        builder.Build(_familyId, doc.Rows);

        var transfer = builder.Transactions.Single(t => t.Amount == 19000m);
        transfer.Type.ShouldBe(TransactionType.Transfer);
        transfer.TargetAccountId.ShouldNotBeNull();
        transfer.AccountId.ShouldNotBe(transfer.TargetAccountId!.Value);

        // Source is "Sovok" (Transfer Out), destination "GazFourteenPersTwoMonth" (Transfer In).
        var source = builder.CreatedAccounts.Single(a => a.Id == transfer.AccountId);
        var target = builder.CreatedAccounts.Single(a => a.Id == transfer.TargetAccountId);
        source.Name.ShouldBe("Sovok");
        target.Name.ShouldBe("GazFourteenPersTwoMonth");
    }

    [Fact]
    public void Build_NeverCreatesNegativeTransferAmounts()
    {
        var builder = EmptyBuilder();
        builder.Build(_familyId, TransactionCsvParser.Parse(TestCsv.Sample).Rows);

        builder.Transactions
            .Where(t => t.Type == TransactionType.Transfer)
            .ShouldAllBe(t => t.Amount > 0);
    }

    [Fact]
    public void Build_NegativeAmountsBecomeExpenses_PositiveBecomeIncome()
    {
        var builder = EmptyBuilder();
        builder.Build(_familyId, TransactionCsvParser.Parse(TestCsv.Sample).Rows);

        builder.Transactions.Where(t => t.Type != TransactionType.Transfer).ShouldAllBe(t =>
            t.Type == (t.Amount > 0 ? TransactionType.Income : TransactionType.Expense));
    }

    [Fact]
    public void Build_CreatesMissingAccountsOncePerName()
    {
        var builder = EmptyBuilder();
        builder.Build(_familyId, TransactionCsvParser.Parse(TestCsv.Sample).Rows);

        builder.CreatedAccounts.Select(a => a.Name).ShouldBeUnique();
        builder.CreatedAccounts.ShouldAllBe(a => a.FamilyId == _familyId);
        builder.CreatedAccounts.Select(a => a.Name).ShouldContain("Credit");
        builder.CreatedAccounts.Select(a => a.Name).ShouldContain("AN-Credit");
        builder.CreatedAccounts.Select(a => a.Name).ShouldContain("Gaz");
    }

    [Fact]
    public void Build_ReusesExistingAccountsByName()
    {
        var existing = new Account { Id = Guid.NewGuid(), FamilyId = _familyId, Name = "Credit", Currency = "RUB" };
        var builder = new TransactionImportBuilder([existing], [], []);

        builder.Build(_familyId, TransactionCsvParser.Parse(TestCsv.Sample).Rows);

        builder.CreatedAccounts.ShouldNotContain(a => a.Name == "Credit");
        builder.Transactions
            .Where(t => t.AccountId == existing.Id)
            .ShouldNotBeEmpty();
    }

    [Fact]
    public void Build_CreatesCategoriesForReferencedNames()
    {
        var builder = EmptyBuilder();
        builder.Build(_familyId, TransactionCsvParser.Parse(TestCsv.Sample).Rows);

        builder.CreatedCategories.Select(c => c.Name).ShouldContain("Food");
        builder.CreatedCategories.Select(c => c.Name).ShouldContain("Renovation");
        builder.CreatedCategories.Select(c => c.Name).ShouldContain("Income");
        builder.CreatedCategories.Select(c => c.Name).ShouldBeUnique();
    }

    [Fact]
    public void Build_SkipsRowsWithSameDateAndAmountAsExistingTransaction()
    {
        // "Credit" -149.00 on 2026-11-07 is already in the database.
        var existingAccount = new Account { Id = Guid.NewGuid(), FamilyId = _familyId, Name = "Credit", Currency = "RUB" };
        var existingTx = new Transaction
        {
            Id = Guid.NewGuid(),
            AccountId = existingAccount.Id,
            Amount = -149.00m,
            Date = new DateTime(2026, 11, 7, 9, 0, 0),
            Description = "already there",
            Type = TransactionType.Expense
        };

        var builder = new TransactionImportBuilder([existingAccount], [], [existingTx]);
        var result = builder.Build(_familyId, TransactionCsvParser.Parse(TestCsv.Sample).Rows);

        result.Skipped.ShouldBe(1);
        result.Imported.ShouldBe(24);
        builder.Transactions.ShouldNotContain(t => t.Amount == -149.00m);
    }

    [Fact]
    public void Build_SameDateDifferentAmount_IsStillImported()
    {
        var existingAccount = new Account { Id = Guid.NewGuid(), FamilyId = _familyId, Name = "Credit", Currency = "RUB" };
        var existingTx = new Transaction
        {
            Id = Guid.NewGuid(),
            AccountId = existingAccount.Id,
            Amount = -1m,
            Date = new DateTime(2026, 11, 7),
            Description = "unrelated",
            Type = TransactionType.Expense
        };

        var builder = new TransactionImportBuilder([existingAccount], [], [existingTx]);
        var result = builder.Build(_familyId, TransactionCsvParser.Parse(TestCsv.Sample).Rows);

        result.Skipped.ShouldBe(0);
    }

    [Fact]
    public void Build_IsIdempotent_DuplicateRowsInSameFileAreSkipped()
    {
        var csv = TestCsv.Header + "\n2026-11-01,10:00,Credit,-10.00,RUB,,,Food,,x,A,B"
                  + "\n2026-11-01,11:00,Credit,-10.00,RUB,,,Food,,x,A,B";

        var result = EmptyBuilder().Build(_familyId, TransactionCsvParser.Parse(csv).Rows);

        result.Imported.ShouldBe(1);
        result.Skipped.ShouldBe(1);
    }

    [Fact]
    public void Build_SecondRunOverSameFile_ImportsNothing()
    {
        var doc = TransactionCsvParser.Parse(TestCsv.Sample);

        var first = EmptyBuilder();
        first.Build(_familyId, doc.Rows);
        var accounts = first.CreatedAccounts;
        var categories = first.CreatedCategories;

        var second = new TransactionImportBuilder(accounts, categories, first.Transactions);
        var result = second.Build(_familyId, doc.Rows);

        result.Imported.ShouldBe(0);
        second.Transactions.ShouldBeEmpty();
        // Every row is recognised: the 25 stored transactions are skipped by date+amount,
        // and the 6 transfer legs collapse into the 3 already stored transfers.
        result.Skipped.ShouldBe(25);
    }

    [Fact]
    public void Build_TransferOutWithoutPartner_ReportsError()
    {
        var csv = TestCsv.Header + "\n2026-11-01,10:00,Sovok,-500.00,RUB,,,,,,Transfer Out,No project,";

        var builder = EmptyBuilder();
        var result = builder.Build(_familyId, [.. TransactionCsvParser.Parse(csv).Rows]);

        result.Imported.ShouldBe(0);
        result.Errors.ShouldContain(e => e.Contains("no matching 'Transfer In'"));
        builder.Transactions.ShouldBeEmpty();
    }

    [Fact]
    public void Build_TransferInWithoutPartner_ReportsError()
    {
        var csv = TestCsv.Header + "\n2026-11-01,10:00,Gaz,500.00,RUB,,,,,,Transfer In,No project,";

        var result = EmptyBuilder().Build(_familyId, [.. TransactionCsvParser.Parse(csv).Rows]);

        result.Imported.ShouldBe(0);
        result.Errors.ShouldContain(e => e.Contains("'Transfer In' without a matching 'Transfer Out'"));
    }

    [Fact]
    public void Build_PairsOnlyMirroredAmountsAtSameTimestamp()
    {
        var csv = TestCsv.Header
                  + "\n2026-11-01,10:00,Sovok,-500.00,RUB,,,,,,Transfer Out,No project,"
                  + "\n2026-11-01,10:00,Gaz,500.00,RUB,,,,,,Transfer In,No project,"
                  + "\n2026-11-02,10:00,Sovok,-700.00,RUB,,,,,,Transfer Out,No project,"
                  + "\n2026-11-02,10:00,Gaz,900.00,RUB,,,,,,Transfer In,No project,";

        var result = EmptyBuilder().Build(_familyId, [.. TransactionCsvParser.Parse(csv).Rows]);

        result.Transfers.ShouldBe(1);
        result.Errors.ShouldNotBeEmpty();
    }

    [Fact]
    public void Build_UsesPayeeNotesAndLocationForDescription()
    {
        var csv = TestCsv.Header + "\n2026-11-01,10:00,Credit,-10.00,RUB,,,Food,,ACME,Somewhere RUS";

        var builder = EmptyBuilder();
        builder.Build(_familyId, [.. TransactionCsvParser.Parse(csv).Rows]);

        builder.Transactions.Single().Description.ShouldBe("ACME · Somewhere RUS");
    }

    [Fact]
    public void Build_FallsBackToAccountNameForDescription()
    {
        var csv = TestCsv.Header + "\n2026-11-01,10:00,Credit,-10.00,RUB,,,Food,,,,";

        var builder = EmptyBuilder();
        builder.Build(_familyId, [.. TransactionCsvParser.Parse(csv).Rows]);

        builder.Transactions.Single().Description.ShouldBe("Credit");
    }

    [Fact]
    public void Build_UsesCurrencyFromRow()
    {
        var csv = TestCsv.Header + "\n2026-11-01,10:00,Wise,-10.00,EUR,,,Food,,x,A,B";

        var builder = EmptyBuilder();
        builder.Build(_familyId, [.. TransactionCsvParser.Parse(csv).Rows]);

        builder.CreatedAccounts.Single().Currency.ShouldBe("EUR");
    }

    [Fact]
    public void Build_AssignsNoCategoryToTransfers()
    {
        var builder = EmptyBuilder();
        builder.Build(_familyId, TransactionCsvParser.Parse(TestCsv.Sample).Rows);

        builder.Transactions
            .Where(t => t.Type == TransactionType.Transfer)
            .ShouldAllBe(t => t.CategoryId == null);
    }
}
