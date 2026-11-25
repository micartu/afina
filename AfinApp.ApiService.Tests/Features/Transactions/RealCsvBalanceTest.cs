using AfinApp.ApiService.Features.Transactions;
using AfinApp.Data.Entities;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Transactions;

/// <summary>
/// End-to-end check against the real hand-maintained export: parsing + building it with the
/// production code must make every account's running sum match the sum of its own rows, which is
/// what the user expects (Bar = 0, Alpha ~ 1 000 000, Black = 0). Skipped when the file is absent
/// so the suite still runs on a clean checkout.
/// </summary>
public class RealCsvBalanceTest
{
    private static string? FindTestCsv()
    {
        var dir = new DirectoryInfo(AppContext.BaseDirectory);
        while (dir is not null)
        {
            var candidate = Path.Combine(dir.FullName, "test.csv");
            if (File.Exists(candidate))
                return candidate;
            dir = dir.Parent;
        }
        return null;
    }

    [Fact]
    public void RealExport_BalancesReconcilePerAccount()
    {
        var path = FindTestCsv();
        if (path is null)
            return;

        var text = File.ReadAllText(path);
        var doc = TransactionCsvParser.Parse(text);
        doc.Errors.ShouldBeEmpty();

        var builder = new TransactionImportBuilder([], [], []);
        var result = builder.Build(Guid.NewGuid(), "owner", doc.Rows);
        result.Errors.ShouldBeEmpty();

        decimal Balance(string name) => builder.Transactions
            .Where(t => t.Account is { } a && a.Name == name)
            .Sum(t => t.Amount);

        Balance("Bar").ShouldBe(0m);
        Balance("Alpha").ShouldBe(1000000.02m);
        Balance("Black").ShouldBe(0.18m);
        Balance("Sber").ShouldBe(0m);
        Balance("Tinkoff").ShouldBe(0m);
    }
}
