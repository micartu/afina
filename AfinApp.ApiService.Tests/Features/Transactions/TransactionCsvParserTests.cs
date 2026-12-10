using AfinApp.ApiService.Features.Transactions;
using AfinApp.Data.Entities;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Transactions;

public class TransactionCsvParserTests
{
    [Fact]
    public void Parse_SampleFile_ReadsEveryNonEmptyDataRow()
    {
        var doc = TransactionCsvParser.Parse(TestCsv.Sample);

        doc.Errors.ShouldBeEmpty();
        // 20 card rows + 1 income + 3 transfer pairs (6 rows) + 1 income = 28
        doc.Rows.Count.ShouldBe(28);
    }

    [Fact]
    public void Parse_SampleFile_MapsColumns()
    {
        var doc = TransactionCsvParser.Parse(TestCsv.Sample);

        var first = doc.Rows[0];
        first.AccountName.ShouldBe("Credit");
        first.Amount.ShouldBe(-149.00m);
        first.Currency.ShouldBe("RUB");
        first.CategoryName.ShouldBe("VPN/Internet");
        first.Payee.ShouldBe("michael");
        first.Location.ShouldBe("Y.M*PHANTOM 9360");
        first.Notes.ShouldBe("VPN NIZHNEVARTOVS RUS");
        first.Date.ShouldBe(new DateTime(2026, 11, 7, 17, 7, 0));
    }

    [Fact]
    public void Parse_TransferRows_ExposeMarkerInProjectColumn()
    {
        var doc = TransactionCsvParser.Parse(TestCsv.Sample);

        var transferIn = doc.Rows.Single(r => r.AccountName == "GazFourteenPersTwoMonth" && r.Amount == 19000m);
        var transferOut = doc.Rows.Single(r => r.AccountName == "Sovok" && r.Amount == -19000m);

        transferIn.Project.ShouldBe("Transfer In");
        transferIn.Notes.ShouldBeNull();
        transferOut.Project.ShouldBe("Transfer Out");
        transferOut.Notes.ShouldBeNull();
    }

    [Fact]
    public void Parse_TransferRow_ExposesTransferMarker()
    {
        var doc = TransactionCsvParser.Parse(TestCsv.Sample);

        var transferIn = doc.Rows.Single(r => r.AccountName == "GazFourteenPersTwoMonth" && r.Amount == 19000m);
        var transferOut = doc.Rows.Single(r => r.AccountName == "Sovok" && r.Amount == -19000m);
        var plain = doc.Rows.Single(r => r.Amount == 312765.05m);

        transferIn.TransferMarker.ShouldBe(TransactionCsvParser.TransferIn);
        transferOut.TransferMarker.ShouldBe(TransactionCsvParser.TransferOut);
        transferIn.CategoryName.ShouldBeNull();
        transferOut.CategoryName.ShouldBeNull();
        plain.TransferMarker.ShouldBeNull();
    }

    [Fact]
    public void Parse_TransferRow_FindsMarkerOutsideTheProjectColumn()
    {
        // Exports are ragged: the marker may land in 'location' instead of 'project'.
        var csv = TestCsv.Header + "\n2026-11-01,10:00,Sovok,-500.00,RUB,,,,,,Transfer Out,No project,";

        var row = TransactionCsvParser.Parse(csv).Rows.Single();

        row.TransferMarker.ShouldBe(TransactionCsvParser.TransferOut);
    }

    [Fact]
    public void Parse_IncomeRow_HasCategory()
    {
        var doc = TransactionCsvParser.Parse(TestCsv.Sample);

        var income = doc.Rows.Single(r => r.Amount == 312765.05m);
        income.CategoryName.ShouldBe("Income");
        income.Notes.ShouldBe("BORK");
        income.Project.ShouldBeNull();
    }

    [Fact]
    public void Parse_Empty_ReturnsNoRows()
    {
        var doc = TransactionCsvParser.Parse("");

        doc.Rows.ShouldBeEmpty();
        doc.Errors.ShouldBeEmpty();
    }

    [Fact]
    public void Parse_WithoutHeader_ReportsError()
    {
        var doc = TransactionCsvParser.Parse("2026-11-07,17:07,Credit,-149.00");

        doc.Rows.ShouldBeEmpty();
        doc.Errors.ShouldContain(e => e.Contains("header"));
    }

    [Fact]
    public void Parse_MissingRequiredColumn_ReportsError()
    {
        var doc = TransactionCsvParser.Parse("date,category\n2026-11-07,Food");

        doc.Rows.ShouldBeEmpty();
        doc.Errors.ShouldContain(e => e.Contains("account") && e.Contains("amount"));
    }

    [Fact]
    public void Parse_RepeatedHeaderBlock_IsSkipped()
    {
        var csv = TestCsv.Header + "\n2026-11-01,10:00,Credit,-10.00,RUB,,,Food,,x,A,B\n"
                  + TestCsv.Header + "\n2026-11-02,10:00,Credit,-20.00,RUB,,,Food,,x,C,D";

        var doc = TransactionCsvParser.Parse(csv);

        doc.Errors.ShouldBeEmpty();
        doc.Rows.Count.ShouldBe(2);
    }

    [Fact]
    public void Parse_QuotedFieldContainingComma_IsOneCell()
    {
        var csv = TestCsv.Header + "\n2026-11-01,10:00,Credit,-10.00,RUB,,,Food,,\"Shop, Inc\",\"Moscow, RU\"";

        var doc = TransactionCsvParser.Parse(csv);

        doc.Errors.ShouldBeEmpty();
        doc.Rows.Single().Payee.ShouldBe("Shop, Inc");
        doc.Rows.Single().Location.ShouldBe("Moscow, RU");
    }

    [Fact]
    public void Parse_InvalidDate_ReportsErrorAndSkipsRow()
    {
        var csv = TestCsv.Header + "\nnot-a-date,10:00,Credit,-10.00,RUB,,,Food,,x,A,B";

        var doc = TransactionCsvParser.Parse(csv);

        doc.Rows.ShouldBeEmpty();
        doc.Errors.ShouldContain(e => e.Contains("invalid date"));
    }

    [Fact]
    public void Parse_InvalidAmount_ReportsErrorAndSkipsRow()
    {
        var csv = TestCsv.Header + "\n2026-11-01,10:00,Credit,abc,RUB,,,Food,,x,A,B";

        var doc = TransactionCsvParser.Parse(csv);

        doc.Rows.ShouldBeEmpty();
        doc.Errors.ShouldContain(e => e.Contains("invalid amount"));
    }

    [Fact]
    public void Parse_ZeroAmountRow_IsIgnored()
    {
        var csv = TestCsv.Header + "\n2026-11-01,10:00,Credit,0.00,RUB,,,Food,,x,A,B";

        TransactionCsvParser.Parse(csv).Rows.ShouldBeEmpty();
    }

    [Fact]
    public void Parse_HandlesCarriageReturns()
    {
        var csv = (TestCsv.Header + "\r\n2026-11-01,10:00,Credit,-10.00,RUB,,,Food,,x,A,B\r\n");

        var doc = TransactionCsvParser.Parse(csv);

        doc.Rows.Count.ShouldBe(1);
        doc.Rows[0].Payee.ShouldBe("x");
    }

    [Theory]
    [InlineData("-149.00", -149.00)]
    [InlineData("19000.00", 19000.00)]
    [InlineData("1,234.56", 1234.56)]
    [InlineData("1.234,56", 1234.56)]
    [InlineData("  42  ", 42)]
    public void TryParseAmount_HandlesFormats(string input, decimal expected)
    {
        TransactionCsvParser.TryParseAmount(input, out var amount).ShouldBeTrue();
        amount.ShouldBe(expected);
    }

    [Theory]
    [InlineData("2026-11-07", "17:07", 2026, 11, 7, 17, 7)]
    [InlineData("07.11.2026", "17:07", 2026, 11, 7, 17, 7)]
    [InlineData("2026-11-07", "", 2026, 11, 7, 0, 0)]
    public void TryParseDate_HandlesFormats(string date, string time, int y, int mo, int d, int h, int mi)
    {
        TransactionCsvParser.TryParseDate(date, time, out var parsed).ShouldBeTrue();
        parsed.ShouldBe(new DateTime(y, mo, d, h, mi, 0));
    }

    [Theory]
    [InlineData("michael", "michael")]
    [InlineData("  Alina  ", "Alina")]
    [InlineData("jury", "jury")]
    [InlineData("ali", "ali")]
    // merchant / corporate payees are not people
    [InlineData("OOO 9360", null)]
    [InlineData("Shop, Inc", null)]
    [InlineData("IP Petrov", null)]
    [InlineData("", null)]
    [InlineData(null, null)]
    public void ResolveActorName_OnlyTrustsPersonalNames(string? payee, string? expected)
    {
        TransactionCsvParser.ResolveActorName(payee).ShouldBe(expected);
    }

    [Fact]
    public void Parse_SetsActorNameFromPayee()
    {
        var csv = TestCsv.Header + "\n2026-11-01,10:00,Credit,-10.00,RUB,,,Food,,olga,A,B";

        var row = TransactionCsvParser.Parse(csv).Rows.Single();

        row.Payee.ShouldBe("olga");
        row.ActorName.ShouldBe("olga");
    }

    [Fact]
    public void Parse_TransferRow_KeepsActorName()
    {
        var csv = TestCsv.Header + "\n2026-11-01,10:00,Sovok,-500.00,RUB,,,,,michael,Transfer Out,No project,";

        var row = TransactionCsvParser.Parse(csv).Rows.Single();

        row.Project.ShouldBe("Transfer Out");
        row.Payee.ShouldBe("michael");
        row.ActorName.ShouldBe("michael");
    }

    [Fact]
    public void SplitLine_HandlesEscapedQuotes()
    {
        TransactionCsvParser.SplitLine("a,\"b\"\"c\",d").ShouldBe(["a", "b\"c", "d"]);
    }

    // Account instructions: `location` names the field, `project` carries the new value.

    [Fact]
    public void Parse_AccountTypeRow_ProducesAnInstructionInsteadOfATransaction()
    {
        var csv = TestCsv.Header + "\n2026-12-01,07:07,Credit,0.00,RUB,,,,,,AccountType,CreditCard,";

        var doc = TransactionCsvParser.Parse(csv);

        doc.Errors.ShouldBeEmpty();
        var row = doc.Rows.Single();
        row.AccountName.ShouldBe("Credit");
        row.AccountTypeChange.ShouldBe(AccountType.CreditCard);
        row.CreditLimitChange.ShouldBeNull();
        row.IsAccountInstruction.ShouldBeTrue();
    }

    [Fact]
    public void Parse_CreditLimitRow_ProducesAnInstruction()
    {
        var csv = TestCsv.Header + "\n2026-12-01,07:07,Credit,0.00,RUB,,,,,,CreditLimit,700000,";

        var row = TransactionCsvParser.Parse(csv).Rows.Single();

        row.CreditLimitChange.ShouldBe(700000m);
        row.AccountTypeChange.ShouldBeNull();
        row.IsAccountInstruction.ShouldBeTrue();
    }

    [Theory]
    [InlineData("CreditCard", AccountType.CreditCard)]
    [InlineData("creditcard", AccountType.CreditCard)]
    [InlineData("Credit Card", AccountType.CreditCard)]
    [InlineData("Savings", AccountType.Savings)]
    [InlineData("Cash", AccountType.Cash)]
    public void Parse_AccountTypeRow_MatchesEnumCaseInsensitively(string value, AccountType expected)
    {
        var csv = TestCsv.Header + $"\n2026-12-01,07:07,Credit,0.00,RUB,,,,,,account type,{value},";

        TransactionCsvParser.Parse(csv).Rows.Single().AccountTypeChange.ShouldBe(expected);
    }

    [Fact]
    public void Parse_AccountTypeRowWithUnknownValue_ReportsErrorAndKeepsNoValue()
    {
        var csv = TestCsv.Header + "\n2026-12-01,07:07,Credit,0.00,RUB,,,,,,AccountType,Debit,";

        var doc = TransactionCsvParser.Parse(csv);

        doc.Errors.ShouldContain(e => e.Contains("unknown AccountType 'Debit'"));
        // The row stays an instruction (so it is never imported as a movement) but carries no value.
        var row = doc.Rows.Single();
        row.IsAccountInstruction.ShouldBeTrue();
        row.AccountTypeChange.ShouldBe(TransactionCsvParser.AccountTypeChangeNotFound);
    }

    [Fact]
    public void Parse_CreditLimitRowWithInvalidValue_ReportsError()
    {
        var csv = TestCsv.Header + "\n2026-12-01,07:07,Credit,0.00,RUB,,,,,,CreditLimit,many,";

        var doc = TransactionCsvParser.Parse(csv);

        doc.Errors.ShouldContain(e => e.Contains("invalid CreditLimit"));
        var row = doc.Rows.Single();
        row.IsAccountInstruction.ShouldBeTrue();
        row.CreditLimitChange.ShouldBeNull();
    }

    [Fact]
    public void Parse_OrdinaryRowWhoseLocationIsATerminal_IsStillATransaction()
    {
        var csv = TestCsv.Header + "\n2026-12-01,07:07,Credit,-700.00,RUB,,,Food,,michael,AccountType,CreditCard,";

        var row = TransactionCsvParser.Parse(csv).Rows.Single();

        row.IsAccountInstruction.ShouldBeFalse();
        row.Amount.ShouldBe(-700.00m);
        row.Location.ShouldBe("AccountType");
    }
}
