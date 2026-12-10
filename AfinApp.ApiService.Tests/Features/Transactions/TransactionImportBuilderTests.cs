using AfinApp.ApiService.Features.Transactions;
using AfinApp.Data.Entities;
using Microsoft.EntityFrameworkCore;
using AfinApp.ApiService.Tests.Helpers;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Transactions;

public class TransactionImportBuilderTests
{
    private readonly Guid _familyId = Guid.NewGuid();
    private readonly string _ownerId = "kc-subject-of-the-caller";

    private static TransactionImportBuilder EmptyBuilder() =>
        new([], [], []);

    [Fact]
    public void Build_SampleFile_CreatesExpectedTransactions()
    {
        var doc = TransactionCsvParser.Parse(TestCsv.Sample);

        var builder = EmptyBuilder();
        var result = builder.Build(_familyId, _ownerId, doc.Rows);

        result.Errors.ShouldBeEmpty();
        // 28 rows: 3 transfer pairs stay 6 rows (one per account and per sign)
        // → 22 plain rows + 6 transfer legs = 28 transactions.
        result.Imported.ShouldBe(28);
        result.Transfers.ShouldBe(3);
        result.Skipped.ShouldBe(0);
        builder.Transactions.Count.ShouldBe(28);
    }

    [Fact]
    public void Build_PairsTransferLegsIntoTwoMirroredTransactions()
    {
        var doc = TransactionCsvParser.Parse(TestCsv.Sample);
        var builder = EmptyBuilder();

        builder.Build(_familyId, _ownerId, doc.Rows);

        // A transfer moves money between two accounts, so it is stored as a negative row on the
        // source and a positive row on the target: the two amounts cancel out.
        var legs = builder.Transactions.Where(t => Math.Abs(t.Amount) == 19000m).ToList();
        legs.Count.ShouldBe(2);
        legs.ShouldAllBe(t => t.Type == TransactionType.Transfer);
        legs.Sum(t => t.Amount).ShouldBe(0m);

        var outgoing = legs.Single(t => t.Amount == -19000m);
        var incoming = legs.Single(t => t.Amount == 19000m);

        // Source is "Sovok" (Transfer Out), destination "GazFourteenPersTwoMonth" (Transfer In).
        var source = builder.CreatedAccounts.Single(a => a.Id == outgoing.AccountId);
        var target = builder.CreatedAccounts.Single(a => a.Id == incoming.AccountId);
        source.Name.ShouldBe("Sovok");
        target.Name.ShouldBe("GazFourteenPersTwoMonth");

        outgoing.TargetAccountId.ShouldBe(target.Id);
        incoming.TargetAccountId.ShouldBe(source.Id);
        outgoing.Description.ShouldBe(incoming.Description);
        outgoing.Date.ShouldBe(incoming.Date);
    }

    [Fact]
    public void Build_TransferLegsKeepTheSumOfAllTransactionsUnchanged()
    {
        var builder = EmptyBuilder();
        var rows = TransactionCsvParser.Parse(TestCsv.Sample).Rows;
        builder.Build(_familyId, _ownerId, rows);

        // Every transfer leg is mirrored by another leg of the opposite sign, so transfers never
        // create or destroy money overall — previously a single +amount row credited the target
        // while the source was left untouched.
        builder.Transactions
            .Where(t => t.Type == TransactionType.Transfer)
            .Sum(t => t.Amount)
            .ShouldBe(0m);

        // And per account nothing appears out of thin air either.
        var perCsvSign = rows.Sum(r => r.Amount);
        builder.Transactions.Sum(t => t.Amount).ShouldBe(perCsvSign);
    }

    [Fact]
    public void Build_NeverCreatesAPositiveOnlyTransfer()
    {
        var builder = EmptyBuilder();
        builder.Build(_familyId, _ownerId, TransactionCsvParser.Parse(TestCsv.Sample).Rows);

        var transfers = builder.Transactions.Where(t => t.Type == TransactionType.Transfer).ToList();
        transfers.Count.ShouldBe(6);
        transfers.Count(t => t.Amount > 0).ShouldBe(3);
        transfers.Count(t => t.Amount < 0).ShouldBe(3);
    }

    [Fact]
    public void Build_NegativeAmountsBecomeExpenses_PositiveBecomeIncome()
    {
        var builder = EmptyBuilder();
        builder.Build(_familyId, _ownerId, TransactionCsvParser.Parse(TestCsv.Sample).Rows);

        builder.Transactions.Where(t => t.Type != TransactionType.Transfer).ShouldAllBe(t =>
            t.Type == (t.Amount > 0 ? TransactionType.Income : TransactionType.Expense));
    }

    [Fact]
    public void Build_CreatesMissingAccountsOncePerName()
    {
        var builder = EmptyBuilder();
        builder.Build(_familyId, _ownerId, TransactionCsvParser.Parse(TestCsv.Sample).Rows);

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

        builder.Build(_familyId, _ownerId, TransactionCsvParser.Parse(TestCsv.Sample).Rows);

        builder.CreatedAccounts.ShouldNotContain(a => a.Name == "Credit");
        builder.Transactions
            .Where(t => t.AccountId == existing.Id)
            .ShouldNotBeEmpty();
    }

    [Fact]
    public void Build_CreatesCategoriesForReferencedNames()
    {
        var builder = EmptyBuilder();
        builder.Build(_familyId, _ownerId, TransactionCsvParser.Parse(TestCsv.Sample).Rows);

        builder.CreatedCategories.Select(c => c.Name).ShouldContain("Food");
        builder.CreatedCategories.Select(c => c.Name).ShouldContain("Renovation");
        builder.CreatedCategories.Select(c => c.Name).ShouldContain("Income");
        builder.CreatedCategories.Select(c => c.Name).ShouldBeUnique();
    }

    [Fact]
    public void Build_SkipsRowsWithSameDateAmountAccountAndDescriptionAsExistingTransaction()
    {
        // "Credit" -149.00 on 2026-11-07 is already in the database – including its description,
        // because the importer renders the same columns (payee · location · notes).
        var existingAccount = new Account { Id = Guid.NewGuid(), FamilyId = _familyId, Name = "Credit", Currency = "RUB" };
        var existingTx = new Transaction
        {
            Id = Guid.NewGuid(),
            AccountId = existingAccount.Id,
            Amount = -149.00m,
            Date = new DateTime(2026, 11, 7, 9, 0, 0),
            Description = "michael · VPN NIZHNEVARTOVS RUS · Y.M*PHANTOM 9360",
            Type = TransactionType.Expense
        };

        var builder = new TransactionImportBuilder([existingAccount], [], [existingTx]);
        var result = builder.Build(_familyId, _ownerId, TransactionCsvParser.Parse(TestCsv.Sample).Rows);

        result.Skipped.ShouldBe(1);
        result.Imported.ShouldBe(27);
        builder.Transactions.ShouldNotContain(t => t.Amount == -149.00m);
    }

    /// <summary>
    /// Regression: a bank export legitimately holds several different payments that happen to
    /// share the day and the amount (four coffees for 48.00). Deduplicating on date+amount alone
    /// dropped all but one of them – the "missing transactions" the import was reporting. The
    /// import now keeps every occurrence the file holds, even byte-identical repeats, because a
    /// hand-maintained file can genuinely list the same coffee twice.
    /// </summary>
    [Fact]
    public void Build_KeepsSameDateAndAmountWhenThePaymentsDiffer()
    {
        var csv = TestCsv.Header
                  + "\n2026-11-01,10:00,Credit,-48.00,RUB,,,FoodElite,,alina,VV_8438_KCO_3 9406,MOSCOW RUS"
                  + "\n2026-11-01,11:40,Credit,-48.00,RUB,,,FoodElite,,alina,SURF COFFEE X 9406,SLAVA MOSCOW RUS"
                  + "\n2026-11-01,10:20,Credit,-48.00,RUB,,,FoodElite,,alina,VV_8438_KCO_3 9406,MOSCOW RUS";

        var result = EmptyBuilder().Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(csv).Rows]);

        result.Imported.ShouldBe(3);
        result.Skipped.ShouldBe(0);
    }

    [Fact]
    public void Build_KeepsSameDayAmountAndDescriptionOnDifferentAccounts()
    {
        var csv = TestCsv.Header
                  + "\n2026-11-01,10:00,Credit,-48.00,RUB,,,Food,,alina,VV_8438_KCO_3 9406,MOSCOW RUS"
                  + "\n2026-11-01,10:00,Black,-48.00,RUB,,,Food,,alina,VV_8438_KCO_3 9406,MOSCOW RUS";

        var result = EmptyBuilder().Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(csv).Rows]);

        result.Imported.ShouldBe(2);
    }

    [Fact]
    public void Build_ExistingTransactionOnAnotherDayDoesNotBlockTheRow()
    {
        var existingAccount = new Account { Id = Guid.NewGuid(), FamilyId = _familyId, Name = "Credit", Currency = "RUB" };
        var existingTx = new Transaction
        {
            Id = Guid.NewGuid(),
            AccountId = existingAccount.Id,
            Amount = -48.00m,
            Date = new DateTime(2026, 11, 2, 10, 0, 0),
            Description = "alina · VV_8438_KCO_3 9406 · MOSCOW RUS",
            Type = TransactionType.Expense
        };

        var csv = TestCsv.Header + "\n2026-11-01,10:00,Credit,-48.00,RUB,,,Food,,alina,VV_8438_KCO_3 9406,MOSCOW RUS";
        var builder = new TransactionImportBuilder([existingAccount], [], [existingTx]);
        var result = builder.Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(csv).Rows]);

        result.Imported.ShouldBe(1);
        result.Skipped.ShouldBe(0);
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
        var result = builder.Build(_familyId, _ownerId, TransactionCsvParser.Parse(TestCsv.Sample).Rows);

        result.Skipped.ShouldBe(0);
    }

    [Fact]
    public void Build_KeepsRepeatedSameAmountRowsWithinOneFile()
    {
        // Two identical 10.00 payments on the same day are two real movements; neither is dropped.
        var csv = TestCsv.Header + "\n2026-11-01,10:00,Credit,-10.00,RUB,,,Food,,x,A,B"
                  + "\n2026-11-01,11:00,Credit,-10.00,RUB,,,Food,,x,A,B";

        var result = EmptyBuilder().Build(_familyId, _ownerId, TransactionCsvParser.Parse(csv).Rows);

        result.Imported.ShouldBe(2);
        result.Skipped.ShouldBe(0);
    }


    [Fact]
    public void Build_SecondRunOverSameFile_ImportsNothing()
    {
        var doc = TransactionCsvParser.Parse(TestCsv.Sample);

        var first = EmptyBuilder();
        first.Build(_familyId, _ownerId, doc.Rows);
        var accounts = first.CreatedAccounts;
        var categories = first.CreatedCategories;

        var second = new TransactionImportBuilder(accounts, categories, first.Transactions);
        var result = second.Build(_familyId, _ownerId, doc.Rows);

        result.Imported.ShouldBe(0);
        second.Transactions.ShouldBeEmpty();
        // Every row is recognised: the 22 plain transactions are skipped by date+amount+account,
        // and the 6 transfer legs match the 6 transfer legs stored by the first run.
        result.Skipped.ShouldBe(28);
    }

    /// <summary>
    /// Regression: the two legs of a transfer are not written in a fixed order. The bank exports
    /// each account's own section, so a file can list the <c>Transfer In</c> first and the
    /// <c>Transfer Out</c> second (as test.csv does on lines 193/194), or the other way round.
    /// Pairing must depend on the marker, never on which leg came first.
    /// </summary>
    [Fact]
    public void Build_TransferInListedBeforeTransferOut_IsStillPaired()
    {
        var csv = TestCsv.Header
                  + "\n2026-10-10,22:07,Alpha,950000.00,RUB,,,,,,Transfer In,No project,"
                  + "\n2026-09-10,22:07,Sber,-950000.00,RUB,,,,,,Transfer Out,No project,";

        var builder = EmptyBuilder();
        var result = builder.Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(csv).Rows]);

        result.Errors.ShouldBeEmpty();
        result.Transfers.ShouldBe(1);
        result.Imported.ShouldBe(2);

        var outgoing = builder.Transactions.Single(t => t.Amount == -950000m);
        var incoming = builder.Transactions.Single(t => t.Amount == 950000m);

        // Source/target come from the marker, not from the order of the rows.
        builder.CreatedAccounts.Single(a => a.Id == outgoing.AccountId).Name.ShouldBe("Sber");
        builder.CreatedAccounts.Single(a => a.Id == incoming.AccountId).Name.ShouldBe("Alpha");
        outgoing.TargetAccountId.ShouldBe(incoming.AccountId);
        incoming.TargetAccountId.ShouldBe(outgoing.AccountId);

        // Each leg keeps its own value date.
        outgoing.Date.ShouldBe(new DateTime(2026, 9, 10, 22, 7, 0));
        incoming.Date.ShouldBe(new DateTime(2026, 10, 10, 22, 7, 0));
    }

    /// <summary>
    /// A reversed file must produce exactly the same result as the canonical order, for every
    /// transfer in the sample export.
    /// </summary>
    [Fact]
    public void Build_ReversedTransferLegOrder_ProducesTheSameTransferSet()
    {
        var rows = TransactionCsvParser.Parse(TestCsv.Sample).Rows.ToList();

        var asWritten = EmptyBuilder();
        asWritten.Build(_familyId, _ownerId, rows);

        // Swap every adjacent In/Out pair in the file.
        var reversed = new List<CsvTransactionRow>(rows);
        for (var i = 0; i < reversed.Count - 1; i++)
        {
            if (reversed[i].TransferMarker is not null && reversed[i + 1].TransferMarker is not null
                && reversed[i].TransferMarker != reversed[i + 1].TransferMarker)
            {
                (reversed[i], reversed[i + 1]) = (reversed[i + 1], reversed[i]);
                i++;
            }
        }

        var flipped = EmptyBuilder();
        var result = flipped.Build(_familyId, _ownerId, reversed);

        result.Errors.ShouldBeEmpty();
        result.Transfers.ShouldBe(asWritten.Transactions.Count(t => t.Type == TransactionType.Transfer) / 2);

        // Compare the transfers as (source, target, amount, date) rows — the generated account
        // ids differ between the two runs, the movement does not.
        static string Signature(IEnumerable<Transaction> transfers, TransactionImportBuilder builder)
        {
            var names = builder.CreatedAccounts.ToDictionary(a => a.Id, a => a.Name);
            return string.Join("|", transfers
                .Select(t => $"{names[t.AccountId]}->{names[t.TargetAccountId!.Value]}:{t.Amount}:{t.Date:O}")
                .OrderBy(s => s, StringComparer.Ordinal));
        }

        Signature(flipped.Transactions.Where(t => t.Type == TransactionType.Transfer), flipped)
            .ShouldBe(Signature(asWritten.Transactions.Where(t => t.Type == TransactionType.Transfer), asWritten));
    }

    /// <summary>
    /// The two legs of one transfer may carry different value dates (test.csv sends 950 000 from
    /// Sber on 2026-08-10 and receives it into Alpha on 2026-10-10). Requiring the same date
    /// rejected the pair, so same-magnitude legs inside a window are matched instead.
    /// </summary>
    [Fact]
    public void Build_PairsTransferLegsWithDifferentValueDates()
    {
        var csv = TestCsv.Header
                  + "\n2026-10-10,22:07,Alpha,950000.00,RUB,,,,,,Transfer In,No project,"
                  + "\n2026-08-10,22:07,Sber,-950000.00,RUB,,,,,,Transfer Out,No project,";

        var result = EmptyBuilder().Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(csv).Rows]);

        result.Transfers.ShouldBe(1);
        result.Errors.ShouldBeEmpty();
    }

    /// <summary>
    /// Widening the match must not let unrelated same-amount movements pair up: a transfer far
    /// outside the window stays unpaired and is reported rather than badly joined.
    /// </summary>
    [Fact]
    public void Build_DoesNotPairSameAmountOutsideTheWindow()
    {
        var outside = TestCsv.Header
                      + "\n2026-11-10,10:00,Alpha,950000.00,RUB,,,,,,Transfer In,No project,"
                      + "\n2026-01-10,10:00,Sber,-950000.00,RUB,,,,,,Transfer Out,No project,";

        var result = EmptyBuilder().Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(outside).Rows]);

        result.Transfers.ShouldBe(0);
        result.Errors.ShouldContain(e => e.Contains("has no matching incoming leg"));
        result.Errors.ShouldContain(e => e.Contains("has no matching outgoing leg"));
    }

    /// <summary>With several same-amount candidates the closest date wins.</summary>
    [Fact]
    public void Build_PairsEachOutgoingLegWithTheClosestIncomingLeg()
    {
        var csv = TestCsv.Header
                  + "\n2026-11-01,10:00,Alpha,500.00,RUB,,,,,,Transfer In,No project,"
                  + "\n2026-11-20,10:00,Alpha,500.00,RUB,,,,,,Transfer In,No project,"
                  + "\n2026-11-19,10:00,Sber,-500.00,RUB,,,,,,Transfer Out,No project,"
                  + "\n2026-11-02,10:00,Sber,-500.00,RUB,,,,,,Transfer Out,No project,";

        var builder = EmptyBuilder();
        var result = builder.Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(csv).Rows]);

        result.Transfers.ShouldBe(2);
        result.Errors.ShouldBeEmpty();
        builder.Transactions
            .Where(t => t.Type == TransactionType.Transfer)
            .Sum(t => t.Amount)
            .ShouldBe(0m);
    }

    [Fact]
    public void Build_TransferOutWithoutPartner_ReportsError()
    {
        var csv = TestCsv.Header + "\n2026-11-01,10:00,Sovok,-500.00,RUB,,,,,,Transfer Out,No project,";

        var builder = EmptyBuilder();
        var result = builder.Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(csv).Rows]);

        result.Imported.ShouldBe(0);
        result.Errors.ShouldContain(e => e.Contains("has no matching incoming leg"));
        builder.Transactions.ShouldBeEmpty();
    }

    [Fact]
    public void Build_TransferInWithoutPartner_ReportsError()
    {
        var csv = TestCsv.Header + "\n2026-11-01,10:00,Gaz,500.00,RUB,,,,,,Transfer In,No project,";

        var result = EmptyBuilder().Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(csv).Rows]);

        result.Imported.ShouldBe(0);
        result.Errors.ShouldContain(e => e.Contains("has no matching outgoing leg"));
    }

    [Fact]
    public void Build_PairsOnlyMirroredAmountsAtSameTimestamp()
    {
        var csv = TestCsv.Header
                  + "\n2026-11-01,10:00,Sovok,-500.00,RUB,,,,,,Transfer Out,No project,"
                  + "\n2026-11-01,10:00,Gaz,500.00,RUB,,,,,,Transfer In,No project,"
                  + "\n2026-11-02,10:00,Sovok,-700.00,RUB,,,,,,Transfer Out,No project,"
                  + "\n2026-11-02,10:00,Gaz,900.00,RUB,,,,,,Transfer In,No project,";

        var result = EmptyBuilder().Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(csv).Rows]);

        result.Transfers.ShouldBe(1);
        result.Errors.ShouldNotBeEmpty();
    }

    /// <summary>
    /// Regression for the reported wrong balances (Bar summed to -18 200 instead of 0, Alpha to
    /// 771 893.77 instead of ~1 000 000). The file is kept by hand, so a leg can be marked
    /// 'Transfer In' while its amount is negative (money really left that account). The sign is
    /// authoritative: it decides which account loses and which gains, so every account's running
    /// sum stays correct regardless of the marker.
    /// </summary>
    [Fact]
    public void Build_TrustsTheSignOverAMislabelledTransferMarker()
    {
        // Both legs are marked 'Transfer In', but the amounts say: 1000 leaves Bar, arrives at Alpha.
        var csv = TestCsv.Header
                  + "\n2026-11-01,10:00,Bar,-1000.00,RUB,,,,,,Transfer In,No project,"
                  + "\n2026-11-01,10:00,Alpha,1000.00,RUB,,,,,,Transfer In,No project,";

        var builder = EmptyBuilder();
        var result = builder.Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(csv).Rows]);

        result.Transfers.ShouldBe(1);
        result.Errors.ShouldBeEmpty();

        var bar = builder.Transactions.Single(t => t.Account!.Name == "Bar");
        var alpha = builder.Transactions.Single(t => t.Account!.Name == "Alpha");

        // The negative leg is the source and the positive leg the target, whatever the marker said.
        bar.Amount.ShouldBe(-1000.00m);
        bar.TargetAccountId.ShouldBe(alpha.AccountId);
        alpha.Amount.ShouldBe(1000.00m);
        alpha.TargetAccountId.ShouldBe(bar.AccountId);

        // The whole point: each account nets to what its own rows said.
        builder.Transactions.Where(t => t.Account!.Name == "Bar").Sum(t => t.Amount).ShouldBe(-1000.00m);
        builder.Transactions.Where(t => t.Account!.Name == "Alpha").Sum(t => t.Amount).ShouldBe(1000.00m);
    }

    /// <summary>
    /// The reported case in full: a transfer whose two legs are both marked 'Transfer Out'
    /// (five such pairs exist in the real export) must still be stored with one negative and one
    /// positive leg, so the accounts reconcile.
    /// </summary>
    [Fact]
    public void Build_PairsTwoLegsThatAreBothMarkedTransferOut()
    {
        var csv = TestCsv.Header
                  + "\n2026-11-01,10:00,Gaz,-250.00,RUB,,,,,,Transfer Out,No project,"
                  + "\n2026-11-01,10:00,Sovok,250.00,RUB,,,,,,Transfer Out,No project,";

        var builder = EmptyBuilder();
        var result = builder.Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(csv).Rows]);

        result.Transfers.ShouldBe(1);
        result.Errors.ShouldBeEmpty();
        builder.Transactions.Sum(t => t.Amount).ShouldBe(0m);
    }

    [Fact]
    public void Build_UsesPayeeNotesAndLocationForDescription()
    {
        var csv = TestCsv.Header + "\n2026-11-01,10:00,Credit,-10.00,RUB,,,Food,,ACME,Somewhere RUS";

        var builder = EmptyBuilder();
        builder.Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(csv).Rows]);

        builder.Transactions.Single().Description.ShouldBe("ACME · Somewhere RUS");
    }

    [Fact]
    public void Build_FallsBackToAccountNameForDescription()
    {
        var csv = TestCsv.Header + "\n2026-11-01,10:00,Credit,-10.00,RUB,,,Food,,,,";

        var builder = EmptyBuilder();
        builder.Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(csv).Rows]);

        builder.Transactions.Single().Description.ShouldBe("Credit");
    }

    [Fact]
    public void Build_UsesCurrencyFromRow()
    {
        var csv = TestCsv.Header + "\n2026-11-01,10:00,Wise,-10.00,EUR,,,Food,,x,A,B";

        var builder = EmptyBuilder();
        builder.Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(csv).Rows]);

        builder.CreatedAccounts.Single().Currency.ShouldBe("EUR");
    }

    [Fact]
    public void Build_AssignsNoCategoryToTransfers()
    {
        var builder = EmptyBuilder();
        builder.Build(_familyId, _ownerId, TransactionCsvParser.Parse(TestCsv.Sample).Rows);

        builder.Transactions
            .Where(t => t.Type == TransactionType.Transfer)
            .ShouldAllBe(t => t.CategoryId == null);
    }

    [Fact]
    public void Build_AttributesRowToExistingFamilyMemberFromPayee()
    {
        var existing = new User
        {
            Id = Guid.NewGuid(),
            FamilyId = _familyId,
            Email = "art@a.ru",
            DisplayName = "michael"
        };

        var builder = new TransactionImportBuilder([], [], [], [existing]);
        var csv = TestCsv.Header + "\n2026-11-01,10:00,Credit,-10.00,RUB,,,Food,,michael,A,B";
        builder.Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(csv).Rows]);

        builder.Transactions.Single().ActorUserId.ShouldBe(existing.Id);
        builder.CreatedUsers.ShouldBeEmpty();
    }

    [Fact]
    public void Build_MatchesFamilyMemberByEmailLocalPart()
    {
        // Members created without an e-mail get a synthetic address; "michael@local.afina"
        // must still be reachable through the payee "michael".
        var existing = new User
        {
            Id = Guid.NewGuid(),
            FamilyId = _familyId,
            Email = "michael@local.afina",
            DisplayName = "Michael Doe"
        };

        var builder = new TransactionImportBuilder([], [], [], [existing]);
        var csv = TestCsv.Header + "\n2026-11-01,10:00,Credit,-10.00,RUB,,,Food,,michael,A,B";
        builder.Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(csv).Rows]);

        builder.Transactions.Single().ActorUserId.ShouldBe(existing.Id);
        builder.CreatedUsers.ShouldBeEmpty();
    }

    [Fact]
    public void Build_CreatesMissingFamilyMemberOncePerPayee()
    {
        var builder = EmptyBuilder();
        var csv = TestCsv.Header
                  + "\n2026-11-01,10:00,Credit,-10.00,RUB,,,Food,,olga,A,B"
                  + "\n2026-11-02,10:00,Credit,-20.00,RUB,,,Food,,olga,C,D"
                  + "\n2026-11-03,10:00,Credit,-30.00,RUB,,,Food,,dmitry,E,F";

        builder.Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(csv).Rows]);

        builder.CreatedUsers.Select(u => u.DisplayName).ShouldBe(["olga", "dmitry"], ignoreOrder: true);
        builder.CreatedUsers.ShouldAllBe(u => u.FamilyId == _familyId);
        builder.CreatedUsers.ShouldAllBe(u => u.Email.EndsWith("@local.afina"));
        builder.CreatedUsers.Select(u => u.Email).ShouldBeUnique();

        var olga = builder.CreatedUsers.Single(u => u.DisplayName == "olga");
        builder.Transactions.Where(t => t.Amount is -10m or -20m).ShouldAllBe(t => t.ActorUserId == olga.Id);
    }

    [Fact]
    public void Build_AttributesTransfersToPayee()
    {
        var builder = EmptyBuilder();
        var csv = TestCsv.Header
                  + "\n2026-11-01,10:00,Sovok,-500.00,RUB,,,,,alina,Transfer Out,No project,"
                  + "\n2026-11-01,10:00,Gaz,500.00,RUB,,,,,alina,Transfer In,No project,";

        builder.Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(csv).Rows]);

        var transfers = builder.Transactions.Where(t => t.Type == TransactionType.Transfer).ToList();
        transfers.Count.ShouldBe(2);
        transfers.ShouldAllBe(t => t.ActorUserId == builder.CreatedUsers.Single(u => u.DisplayName == "alina").Id);
        builder.CreatedUsers.Count.ShouldBe(1);
    }

    [Fact]
    public void Build_LeavesActorEmptyWhenPayeeIsNotAPerson()
    {
        var builder = EmptyBuilder();
        var csv = TestCsv.Header
                  + "\n2026-11-01,10:00,Credit,-10.00,RUB,,,Robots,," + "OOO 9360" + ",A,B"
                  + "\n2026-11-02,10:00,Credit,-20.00,RUB,,,Food,,,,C,D";

        builder.Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(csv).Rows]);

        builder.Transactions.ShouldAllBe(t => t.ActorUserId == null);
        builder.CreatedUsers.ShouldBeEmpty();
    }

    /// <summary>
    /// Regression: the import handler seeds the builder from entities loaded by one context
    /// and then stores the produced graph with `DbSet.AddRange`. EF treats an untracked
    /// entity that reaches the graph through a *navigation* as new, even when its primary key
    /// already exists — which used to make the import re-INSERT existing categories and fail
    /// with `duplicate key value violates unique constraint "PK_Categories"`.
    ///
    /// Only newly created entities may travel through navigations; reused ones contribute
    /// their foreign key value alone.
    /// </summary>
    [Fact]
    public void Build_ReusedAccountAndCategory_AreNotMarkedAsNew()
    {
        var existingAccount = new Account { Id = Guid.NewGuid(), FamilyId = _familyId, Name = "Credit", Currency = "RUB" };
        var existingCategory = new Category
        {
            Id = Guid.NewGuid(),
            Name = "Food",
            Type = TransactionType.Expense,
            HexColor = "#64748b"
        };

        var builder = new TransactionImportBuilder([existingAccount], [existingCategory], []);
        var csv = TestCsv.Header + "\n2026-11-01,10:00,Credit,-10.00,RUB,,,Food,,x,A,B";
        builder.Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(csv).Rows]);

        var options = new DbContextOptionsBuilder<ImportTestContext>()
            .UseInMemoryDatabase($"import-{Guid.NewGuid()}")
            .Options;
        using var ctx = new ImportTestContext(options);
        ctx.Categories.Add(existingCategory);
        ctx.Accounts.Add(existingAccount);
        ctx.SaveChanges();
        ctx.ChangeTracker.Clear();

        ctx.Transactions.AddRange(builder.Transactions);

        ctx.ChangeTracker.Entries<Transaction>().ShouldAllBe(e => e.State == EntityState.Added);
        ctx.ChangeTracker.Entries<Category>().ShouldBeEmpty();
        ctx.ChangeTracker.Entries<Account>().ShouldBeEmpty();
    }

    /// <summary>Entities created by the import still have to reach the store.</summary>
    [Fact]
    public void Build_NewAccountAndCategory_AreMarkedAsNew()
    {
        var builder = EmptyBuilder();
        var csv = TestCsv.Header + "\n2026-11-01,10:00,Fresh,10.00,RUB,,,Brand New,,x,A,B";
        builder.Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(csv).Rows]);

        var options = new DbContextOptionsBuilder<ImportTestContext>()
            .UseInMemoryDatabase($"import-{Guid.NewGuid()}")
            .Options;
        using var ctx = new ImportTestContext(options);

        ctx.Transactions.AddRange(builder.Transactions);

        ctx.ChangeTracker.Entries<Category>().ShouldAllBe(e => e.State == EntityState.Added);
        ctx.ChangeTracker.Entries<Account>().ShouldAllBe(e => e.State == EntityState.Added);
    }

    private sealed class ImportTestContext(DbContextOptions<ImportTestContext> options) : DbContext(options)
    {
        public DbSet<Category> Categories => Set<Category>();
        public DbSet<Account> Accounts => Set<Account>();
        public DbSet<Transaction> Transactions => Set<Transaction>();
    }

    // ----------------------------------------------------------------
    // AccountType / CreditLimit instructions
    // ----------------------------------------------------------------

    [Fact]
    public void Build_AccountTypeInstruction_ChangesTheAccountAndStoresNoTransaction()
    {
        var builder = EmptyBuilder();
        var csv = TestCsv.Header
                  + "\n2026-12-01,07:07,Credit,0.00,RUB,,,,,,AccountType,CreditCard,"
                  + "\n2026-12-01,07:07,Credit,-100.00,RUB,,,Food,,michael,SHOP,MOSCOW RUS";

        var result = builder.Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(csv).Rows]);

        result.Errors.ShouldBeEmpty();
        result.Imported.ShouldBe(1);
        // The instruction created the account, so the caller stores it whole; it is not "updated".
        result.AccountsUpdated.ShouldBe(0);
        builder.UpdatedAccounts.ShouldBeEmpty();

        var account = builder.CreatedAccounts.Single(a => a.Name == "Credit");
        account.Type.ShouldBe(AccountType.CreditCard);
    }

    [Fact]
    public void Build_CreditLimitInstruction_SetsTheLimitOnTheCreditCard()
    {
        var credit = new Account
        {
            Id = Guid.NewGuid(),
            FamilyId = _familyId,
            Name = "Credit",
            Type = AccountType.CreditCard,
            Currency = "RUB",
            CreditLimit = 100000m
        };

        var csv = TestCsv.Header + "\n2026-12-01,07:07,Credit,0.00,RUB,,,,,,CreditLimit,700000,";
        var builder = new TransactionImportBuilder([credit], [], []);

        var result = builder.Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(csv).Rows]);

        result.Errors.ShouldBeEmpty();
        result.Imported.ShouldBe(0);
        result.AccountsUpdated.ShouldBe(1);
        credit.CreditLimit.ShouldBe(700000m);
        builder.UpdatedAccounts.ShouldBe([credit]);
    }

    [Fact]
    public void Build_AccountTypeThenCreditLimit_AppliesBothInFileOrder()
    {
        // The example file declares the card first and sets its limit afterwards; the second
        // instruction must see the type the first one set, even on a freshly created account.
        var builder = EmptyBuilder();
        var csv = TestCsv.Header
                  + "\n2026-12-01,07:07,Alpha,0.00,RUB,,,,,,AccountType,CreditCard,"
                  + "\n2026-12-01,07:07,Alpha,0.00,RUB,,,,,,CreditLimit,250000,";

        var result = builder.Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(csv).Rows]);

        result.Errors.ShouldBeEmpty();
        result.Imported.ShouldBe(0);
        // Both instructions land on the account this import created, so nothing extra to save.
        result.AccountsUpdated.ShouldBe(0);
        builder.UpdatedAccounts.ShouldBeEmpty();

        var alpha = builder.CreatedAccounts.Single(a => a.Name == "Alpha");
        alpha.Type.ShouldBe(AccountType.CreditCard);
        alpha.CreditLimit.ShouldBe(250000m);
    }

    [Fact]
    public void Build_CreditLimitOnANonCreditAccount_IsReportedAndIgnored()
    {
        var gaz = new Account
        {
            Id = Guid.NewGuid(),
            FamilyId = _familyId,
            Name = "Gaz",
            Type = AccountType.Checking,
            Currency = "RUB"
        };

        var csv = TestCsv.Header + "\n2026-12-01,07:07,Gaz,0.00,RUB,,,,,,CreditLimit,5000,";
        var builder = new TransactionImportBuilder([gaz], [], []);

        var result = builder.Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(csv).Rows]);

        result.Errors.ShouldContain(e => e.Contains("not a credit card"));
        result.AccountsUpdated.ShouldBe(0);
        gaz.CreditLimit.ShouldBeNull();
        builder.UpdatedAccounts.ShouldBeEmpty();
    }

    [Fact]
    public void Build_ChangingTypeAwayFromCreditCard_DropsTheLimit()
    {
        var card = new Account
        {
            Id = Guid.NewGuid(),
            FamilyId = _familyId,
            Name = "Credit",
            Type = AccountType.CreditCard,
            Currency = "RUB",
            CreditLimit = 700000m
        };

        var csv = TestCsv.Header + "\n2026-12-01,07:07,Credit,0.00,RUB,,,,,,AccountType,Checking,";
        new TransactionImportBuilder([card], [], [])
            .Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(csv).Rows]);

        card.Type.ShouldBe(AccountType.Checking);
        card.CreditLimit.ShouldBeNull();
    }

    [Fact]
    public void Build_InstructionOnAnExistingAccount_IsNotReportedAsCreated()
    {
        var card = new Account
        {
            Id = Guid.NewGuid(),
            FamilyId = _familyId,
            Name = "Credit",
            Type = AccountType.CreditCard,
            Currency = "RUB"
        };

        var csv = TestCsv.Header + "\n2026-12-01,07:07,Credit,0.00,RUB,,,,,,CreditLimit,700000,";
        var builder = new TransactionImportBuilder([card], [], []);

        builder.Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(csv).Rows]);

        // The caller persists updated accounts itself; a duplicate in CreatedAccounts would make
        // AddRange try to insert it a second time.
        builder.CreatedAccounts.ShouldBeEmpty();
        builder.UpdatedAccounts.Count.ShouldBe(1);
    }

    [Fact]
    public void Build_InstructionsDoNotBreakBalancesOfTheRealFile()
    {
        // Nothing but instructions: no transaction may appear out of a 0.00 row.
        var builder = EmptyBuilder();
        var csv = TestCsv.Header
                  + "\n2026-12-01,07:07,Alpha,0.00,RUB,,,,,,AccountType,CreditCard,"
                  + "\n2026-12-01,07:07,Credit,0.00,RUB,,,,,,AccountType,CreditCard,"
                  + "\n2026-12-01,07:07,Alpha,0.00,RUB,,,,,,CreditLimit,250000,"
                  + "\n2026-12-01,07:07,Credit,0.00,RUB,,,,,,CreditLimit,700000,";

        var result = builder.Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(csv).Rows]);

        result.Errors.ShouldBeEmpty();
        builder.Transactions.ShouldBeEmpty();
        result.Imported.ShouldBe(0);
    }

    [Fact]
    public void Build_SampleFileWithInstructionPreamble_SetsUpTheCardsNamedInTheFile()
    {
        // The four rows the hand-maintained export now starts with, followed by the sample
        // file: the cards are configured first and every movement is imported as before.
        var csv = TestCsv.Header
                  + "\n2026-12-01,07:07,Alpha,0.00,RUB,,,,,,AccountType,CreditCard,"
                  + "\n2026-12-01,07:07,Credit,0.00,RUB,,,,,,AccountType,CreditCard,"
                  + "\n2026-12-01,07:07,Alpha,0.00,RUB,,,,,,CreditLimit,250000,"
                  + "\n2026-12-01,07:07,Credit,0.00,RUB,,,,,,CreditLimit,700000,"
                  + "\n" + TestCsv.Sample;

        var builder = EmptyBuilder();
        var result = builder.Build(_familyId, _ownerId, [.. TransactionCsvParser.Parse(csv).Rows]);

        result.Errors.ShouldBeEmpty();
        // Alpha and Credit are created by the 'AccountType' rows, so no account the caller already
        // has is touched: the whole import is new rows.
        result.AccountsUpdated.ShouldBe(0);
        result.Transfers.ShouldBe(3);
        builder.Transactions.ShouldNotContain(t => t.Amount == 0m);

        var alpha = builder.CreatedAccounts.Single(a => a.Name == "Alpha");
        alpha.Type.ShouldBe(AccountType.CreditCard);
        alpha.CreditLimit.ShouldBe(250000m);

        var credit = builder.CreatedAccounts.Single(a => a.Name == "Credit");
        credit.Type.ShouldBe(AccountType.CreditCard);
        credit.CreditLimit.ShouldBe(700000m);
    }
}
