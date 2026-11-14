using AfinApp.Data.Entities;

namespace AfinApp.ApiService.Features.Transactions;

public sealed record ImportResult(
        int Imported,
        int Skipped,
        int Transfers,
        IReadOnlyList<string> Errors
        );

/// <summary>
/// Turns parsed CSV rows into <see cref="Transaction"/> entities for one family.
///
/// Rules:
/// <list type="bullet">
/// <item>Rows whose <c>project</c> is <c>Transfer Out</c> / <c>Transfer In</c> are paired by
/// amount + timestamp into a single <see cref="TransactionType.Transfer"/> (source → target).</item>
/// <item>Every other row becomes Income (amount &gt; 0) or Expense (amount &lt; 0).</item>
/// <item>Rows matching an existing transaction on the same day with the same amount are skipped.</item>
/// <item>Accounts and categories referenced by the CSV are created when they do not exist yet.</item>
/// </list>
///
/// Stateful on purpose so it can be unit-tested without a database: construct it with the
/// currently known entities, feed it rows, then read the generated entities back.
/// </summary>
public sealed class TransactionImportBuilder
{
    /// <summary>Default colour used for categories created by the importer.</summary>
    public const string DefaultCategoryColor = "#64748b";

    /// <summary>Kind used for category name lookups: income and expense categories are distinct.</summary>
    private readonly record struct CategoryKey(string Name, TransactionType Type)
    {
        public override string ToString() => $"{Type}:{Name}";
    }

    /// <summary>A transaction is considered a duplicate when it shares the day and the exact amount.</summary>
    private readonly record struct TransactionKey(DateTime Day, decimal Amount);

    private readonly HashSet<TransactionKey> _seenKeys;
    private readonly Dictionary<string, Account> _accounts;
    private readonly Dictionary<CategoryKey, Category> _categories;

    private readonly List<Account> _createdAccounts = [];
    private readonly List<Category> _createdCategories = [];

    /// <summary>
    /// Ids of the entities this import creates. Only these may be linked through navigation
    /// properties: the caller persists the graph with a plain <c>AddRange</c>, and EF marks
    /// every untracked entity that is reachable through a navigation as `Added` — including
    /// ones that already exist, which collides on the primary key.
    /// </summary>
    private readonly HashSet<Guid> _newAccountIds = [];
    private readonly HashSet<Guid> _newCategoryIds = [];

    public TransactionImportBuilder(
        IEnumerable<Account> accounts,
        IEnumerable<Category> categories,
        IEnumerable<Transaction> existingTransactions)
    {
        _accounts = accounts.ToDictionary(a => a.Name.Trim(), StringComparer.OrdinalIgnoreCase);
        _categories = categories.ToDictionary(c => Key(c.Name, c.Type));
        _seenKeys = existingTransactions.Select(t => KeyFor(t.Date, t.Amount)).ToHashSet();
    }

    public IReadOnlyList<Account> CreatedAccounts => _createdAccounts;
    public IReadOnlyList<Category> CreatedCategories => _createdCategories;
    public List<Transaction> Transactions { get; } = [];

    /// <summary>
    /// Builds entities for the supplied rows. <paramref name="familyId"/> owns all newly created records.
    /// </summary>
    public ImportResult Build(Guid familyId, IEnumerable<CsvTransactionRow> rows)
    {
        var errors = new List<string>();
        var all = rows.ToList();
        var skipped = 0;
        var transfers = 0;

        var transferOutRows = new List<(CsvTransactionRow Row, Account Source)>();
        var transferInRows = new List<(CsvTransactionRow Row, Account Target)>();
        var plainRows = new List<CsvTransactionRow>();

        foreach (var row in all)
        {
            if (TransactionCsvParser.IsMarker(row.Project, TransactionCsvParser.TransferOut))
                transferOutRows.Add((row, GetOrCreateAccount(familyId, row.AccountName, row.Currency)));
            else if (TransactionCsvParser.IsMarker(row.Project, TransactionCsvParser.TransferIn))
                transferInRows.Add((row, GetOrCreateAccount(familyId, row.AccountName, row.Currency)));
            else
                plainRows.Add(row);
        }

        // 1. Pair the two legs of every transfer.
        var availableIn = new List<(CsvTransactionRow Row, Account Target)>(transferInRows);

        foreach (var (outRow, source) in transferOutRows)
        {
            var partnerIndex = availableIn.FindIndex(inRow =>
                inRow.Row.Date == outRow.Date &&
                Math.Abs(inRow.Row.Amount) == Math.Abs(outRow.Amount));

            if (partnerIndex < 0)
            {
                errors.Add($"Line {outRow.LineNumber}: no matching 'Transfer In' found for transfer of {outRow.Amount}.");
                continue;
            }

            var partner = availableIn[partnerIndex];
            availableIn.RemoveAt(partnerIndex);

            var amount = Math.Abs(outRow.Amount);
            var key = KeyFor(outRow.Date, amount);
            if (!TryReserve(key))
            {
                skipped++;
                continue;
            }

            // The counter leg on the destination account is implicitly created by the transfer,
            // so remember it too – otherwise a mirrored CSV row would be imported twice.
            _seenKeys.Add(KeyFor(outRow.Date, -amount));

            Transactions.Add(new Transaction
            {
                Id = Guid.NewGuid(),
                AccountId = source.Id,
                // Only a freshly created account may be attached; an existing one is already
                // in the store and is referenced by id alone.
                Account = _newAccountIds.Contains(source.Id) ? source : null!,
                TargetAccountId = partner.Target.Id,
                Amount = amount,
                Date = outRow.Date,
                Description = Describe(outRow),
                Type = TransactionType.Transfer,
                CategoryId = null
            });
            transfers++;
        }

        foreach (var (row, _) in availableIn)
            errors.Add($"Line {row.LineNumber}: 'Transfer In' without a matching 'Transfer Out' was ignored.");

        // 2. Everything else is a plain income/expense movement.
        foreach (var row in plainRows)
        {
            if (!TryReserve(KeyFor(row.Date, row.Amount)))
            {
                skipped++;
                continue;
            }

            var account = GetOrCreateAccount(familyId, row.AccountName, row.Currency);
            var type = row.Amount > 0 ? TransactionType.Income : TransactionType.Expense;
            var category = GetOrCreateCategory(row.CategoryName, type);

            Transactions.Add(new Transaction
            {
                Id = Guid.NewGuid(),
                AccountId = account.Id,
                // Navigations are set for entities created by this import only: they are what
                // lets EF order the INSERTs (accounts and categories first, then the
                // transactions). Reused entities are already stored and are referenced by
                // their foreign key alone, otherwise EF would try to INSERT them again.
                Account = _newAccountIds.Contains(account.Id) ? account : null!,
                CategoryId = category?.Id,
                Category = category is not null && _newCategoryIds.Contains(category.Id)
                    ? category
                    : null,
                Amount = row.Amount,
                Date = row.Date,
                Description = Describe(row),
                Type = type,
                TargetAccountId = null
            });
        }

        return new ImportResult(Transactions.Count, skipped, transfers, errors);
    }

    private bool TryReserve(TransactionKey key) => _seenKeys.Add(key);

    private static TransactionKey KeyFor(DateTime date, decimal amount) => new(date.Date, amount);

    private static CategoryKey Key(string name, TransactionType type) =>
        new(name.Trim().ToLowerInvariant(), type);

    private Account GetOrCreateAccount(Guid familyId, string name, string currency)
    {
        if (_accounts.TryGetValue(name.Trim(), out var existing))
            return existing;

        var account = new Account
        {
            Id = Guid.NewGuid(),
            FamilyId = familyId,
            Name = name.Trim(),
            Type = AccountType.Checking,
            Currency = string.IsNullOrWhiteSpace(currency) ? "RUB" : currency.Trim(),
            InitialBalance = 0m
        };

        _accounts[name.Trim()] = account;
        _createdAccounts.Add(account);
        _newAccountIds.Add(account.Id);
        return account;
    }

    private Category? GetOrCreateCategory(string? name, TransactionType type)
    {
        if (string.IsNullOrWhiteSpace(name))
            return null;

        var key = Key(name, type);
        if (_categories.TryGetValue(key, out var existing))
            return existing;

        var category = new Category
        {
            Id = Guid.NewGuid(),
            Name = name.Trim(),
            Type = type,
            HexColor = DefaultCategoryColor
        };

        _categories[key] = category;
        _createdCategories.Add(category);
        _newCategoryIds.Add(category.Id);
        return category;
    }

    private static string Describe(CsvTransactionRow row)
    {
        var parts = new[] { row.Payee, row.Notes, row.Location, row.Parent }
            .Where(p => !string.IsNullOrWhiteSpace(p))
            .Select(p => p!.Trim())
            .ToList();

        return parts.Count > 0 ? string.Join(" · ", parts) : row.AccountName;
    }
}
