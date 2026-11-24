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
/// <item>Rows whose <see cref="CsvTransactionRow.TransferMarker"/> is <c>Transfer Out</c> / <c>Transfer In</c>
/// are paired into one transfer, whatever order they appear in the file. The pair is stored as
/// two <see cref="TransactionType.Transfer"/> transactions — one negative on the source account,
/// one positive on the target account — so that every account's running sum stays correct
/// (a single positive row would mint money on the destination and leave the source untouched).</item>
/// <item>Every other row becomes Income (amount &gt; 0) or Expense (amount &lt; 0).</item>
/// <item>Rows matching an existing transaction on the same day with the same amount are skipped.</item>
/// <item>Accounts and categories referenced by the CSV are created when they do not exist yet.</item>
/// <item>The row's <c>payee</c> names the family member who made the movement; a member that
/// does not exist yet is created (see <see cref="TransactionCsvParser.ResolveActorName"/>).</item>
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

    /// <summary>
    /// A transaction is a duplicate when it shares the day, the exact amount, the account and
    /// the description. Amount + day alone is not enough: a bank export legitimately contains
    /// several distinct payments with the same amount on the same day (four coffees for 48.00),
    /// and keying on date+amount silently dropped every one of them but the first.
    ///
    /// Transfers add the direction, because the two legs of one transfer are the only case
    /// where the same day/amount/account/description legitimately occurs with both signs
    /// (an account transferring to itself, or a mirror leg written back to back).
    /// </summary>
    private readonly record struct TransactionKey(DateTime Day, decimal Amount, Guid AccountId, string Description)
    {
        public static TransactionKey For(DateTime date, decimal amount, Guid accountId, string description) =>
            new(date.Date, amount, accountId, description);
    }

    private readonly HashSet<TransactionKey> _seenKeys;
    private readonly Dictionary<string, Account> _accounts;
    private readonly Dictionary<CategoryKey, Category> _categories;
    private readonly Dictionary<string, User> _users;

    private readonly List<Account> _createdAccounts = [];
    private readonly List<Category> _createdCategories = [];
    private readonly List<User> _createdUsers = [];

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
        IEnumerable<Transaction> existingTransactions,
        IEnumerable<User>? users = null)
    {
        _accounts = accounts.ToDictionary(a => a.Name.Trim(), StringComparer.OrdinalIgnoreCase);
        _categories = categories.ToDictionary(c => Key(c.Name, c.Type));
        _seenKeys = existingTransactions.Select(t => KeyFor(t)).ToHashSet();

        // A payee is matched against the display name first and the e-mail local part second,
        // so "michael" finds both the Keycloak user (art@a.ru labelled "michael") and a
        // synthetic member stored as "michael@local.afina". First entry wins on duplicates.
        _users = new Dictionary<string, User>(StringComparer.OrdinalIgnoreCase);
        foreach (var user in users ?? [])
        {
            _users.TryAdd(user.DisplayName, user);
            if (UserAliases(user) is { } alias)
                _users.TryAdd(alias, user);
        }
    }

    public IReadOnlyList<Account> CreatedAccounts => _createdAccounts;
    public IReadOnlyList<Category> CreatedCategories => _createdCategories;
    public IReadOnlyList<User> CreatedUsers => _createdUsers;
    public List<Transaction> Transactions { get; } = [];

    /// <summary>
    /// Builds entities for the supplied rows. <paramref name="familyId"/> and
    /// <paramref name="ownerId"/> are stamped on every record the import creates, so the rows
    /// stay private to the user who imported them.
    /// </summary>
    public ImportResult Build(Guid familyId, string ownerId, IEnumerable<CsvTransactionRow> rows)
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
            if (TransactionCsvParser.IsMarker(row.TransferMarker, TransactionCsvParser.TransferOut))
                transferOutRows.Add((row, GetOrCreateAccount(familyId, ownerId, row.AccountName, row.Currency)));
            else if (TransactionCsvParser.IsMarker(row.TransferMarker, TransactionCsvParser.TransferIn))
                transferInRows.Add((row, GetOrCreateAccount(familyId, ownerId, row.AccountName, row.Currency)));
            else
                plainRows.Add(row);
        }

        // 1. Pair the two legs of every transfer, then store both of them.
        //
        // The legs are matched on amount + timestamp in *either* direction: the export is free
        // to list the incoming leg before the outgoing one (and often does, since each account's
        // section is exported separately). Sorting the candidates by their distance from the
        // outgoing row keeps the pairing stable when several transfers share an amount and a day.
        var availableIn = new List<(CsvTransactionRow Row, Account Target)>(transferInRows);

        foreach (var (outRow, source) in transferOutRows)
        {
            var partnerIndex = Enumerable.Range(0, availableIn.Count)
                .Where(index => IsMirrorLeg(outRow, availableIn[index].Row))
                .OrderBy(index => Math.Abs((availableIn[index].Row.Date - outRow.Date).Ticks))
                .ThenBy(index => index)
                .DefaultIfEmpty(-1)
                .First();

            if (partnerIndex < 0)
            {
                errors.Add($"Line {outRow.LineNumber}: no matching 'Transfer In' found for transfer of {outRow.Amount}.");
                continue;
            }

            var partner = availableIn[partnerIndex];
            availableIn.RemoveAt(partnerIndex);

            var amount = Math.Abs(outRow.Amount);
            var description = Describe(outRow);

            // Two rows make up the transfer: money leaves the source and arrives at the target.
            // Storing only one of them (previously a single +amount row on the source account)
            // left the source balance untouched and credited the target out of thin air, so the
            // two legs are always written together with opposite signs.
            var legKeys = new[]
            {
                TransactionKey.For(outRow.Date, -amount, source.Id, description),
                TransactionKey.For(partner.Row.Date, amount, partner.Target.Id, description)
            };

            // Both legs or none: a half-stored transfer is exactly the inconsistency this avoids.
            // A re-import finds both legs already stored and counts both as skipped.
            if (!legKeys.All(k => !_seenKeys.Contains(k)))
            {
                skipped += legKeys.Length;
                continue;
            }

            foreach (var key in legKeys)
                _seenKeys.Add(key);

            Transactions.Add(new Transaction
            {
                Id = Guid.NewGuid(),
                AccountId = source.Id,
                // Only a freshly created account may be attached; an existing one is already
                // in the store and is referenced by id alone.
                Account = _newAccountIds.Contains(source.Id) ? source : null!,
                TargetAccountId = partner.Target.Id,
                Amount = -amount,
                Date = outRow.Date,
                Description = description,
                Type = TransactionType.Transfer,
                CategoryId = null,
                OwnerId = ownerId,
                ActorUserId = GetOrCreateUser(familyId, ownerId, outRow.ActorName)?.Id
            });

            Transactions.Add(new Transaction
            {
                Id = Guid.NewGuid(),
                AccountId = partner.Target.Id,
                Account = _newAccountIds.Contains(partner.Target.Id) ? partner.Target : null!,
                TargetAccountId = source.Id,
                Amount = amount,
                Date = partner.Row.Date,
                Description = description,
                Type = TransactionType.Transfer,
                CategoryId = null,
                OwnerId = ownerId,
                ActorUserId = GetOrCreateUser(familyId, ownerId, partner.Row.ActorName)?.Id
            });

            transfers++;
        }

        foreach (var (row, _) in availableIn)
            errors.Add($"Line {row.LineNumber}: 'Transfer In' without a matching 'Transfer Out' was ignored.");

        // 2. Everything else is a plain income/expense movement.
        foreach (var row in plainRows)
        {
            var account = GetOrCreateAccount(familyId, ownerId, row.AccountName, row.Currency);
            var type = row.Amount > 0 ? TransactionType.Income : TransactionType.Expense;
            var category = GetOrCreateCategory(ownerId, row.CategoryName, type);

            if (!TryReserve(KeyFor(row.Date, row.Amount, account.Id, Describe(row))))
            {
                skipped++;
                continue;
            }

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
                TargetAccountId = null,
                OwnerId = ownerId,
                ActorUserId = GetOrCreateUser(familyId, ownerId, row.ActorName)?.Id
            });
        }

        return new ImportResult(Transactions.Count, skipped, transfers, errors);
    }

    private bool TryReserve(TransactionKey key) => _seenKeys.Add(key);

    /// <summary>How far apart the two value dates of one transfer may be (in days).</summary>
    public const int TransferPairWindowDays = 180;

    /// <summary>
    /// Whether two transfer legs describe the same movement: same magnitude, and value dates no
    /// further apart than <see cref="TransferPairWindowDays"/>.
    ///
    /// The date is no longer compared for equality. Each account gets its own value date for its
    /// side of the transfer, so the two legs can legitimately be dated differently — the sample
    /// export pairs a <c>Transfer In</c> dated 2026-10-10 with a <c>Transfer Out</c> dated
    /// 2026-08-10 for the same 950 000. Exact-date matching rejected every such pair. The window
    /// stays tight enough to keep a transfer apart from an unrelated same-amount movement months
    /// later, and the closest candidate wins when several are in range.
    ///
    /// The sign is deliberately not checked either: it belongs to each leg's own account, and the
    /// legs appear in the file in either order.
    /// </summary>
    private static bool IsMirrorLeg(CsvTransactionRow outRow, CsvTransactionRow inRow) =>
        Math.Abs(inRow.Amount) == Math.Abs(outRow.Amount) &&
        Math.Abs((inRow.Date - outRow.Date).TotalDays) <= TransferPairWindowDays;

    private static TransactionKey KeyFor(DateTime date, decimal amount, Guid accountId, string description) =>
        TransactionKey.For(date, amount, accountId, description);

    private static TransactionKey KeyFor(Transaction transaction) =>
        TransactionKey.For(transaction.Date, transaction.Amount, transaction.AccountId, transaction.Description);

    private static CategoryKey Key(string name, TransactionType type) =>
        new(name.Trim().ToLowerInvariant(), type);

    private Account GetOrCreateAccount(Guid familyId, string ownerId, string name, string currency)
    {
        if (_accounts.TryGetValue(name.Trim(), out var existing))
            return existing;

        var account = new Account
        {
            Id = Guid.NewGuid(),
            FamilyId = familyId,
            OwnerId = ownerId,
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

    private Category? GetOrCreateCategory(string ownerId, string? name, TransactionType type)
    {
        if (string.IsNullOrWhiteSpace(name))
            return null;

        var key = Key(name, type);
        if (_categories.TryGetValue(key, out var existing))
            return existing;

        var category = new Category
        {
            Id = Guid.NewGuid(),
            OwnerId = ownerId,
            Name = name.Trim(),
            Type = type,
            HexColor = DefaultCategoryColor
        };

        _categories[key] = category;
        _createdCategories.Add(category);
        _newCategoryIds.Add(category.Id);
        return category;
    }

    private static string? UserAliases(User user)
    {
        var email = user.Email.Trim();
        if (string.IsNullOrEmpty(email))
            return null;

        var at = email.IndexOf('@');
        return at > 0 ? email[..at] : null;
    }

    /// <summary>
    /// Resolves a payee to a family member, creating one when the name is unknown.
    /// Created members get a synthetic e-mail (the same convention
    /// <c>CreateUserHandler</c> uses) because they never sign in through Keycloak.
    /// </summary>
    private User? GetOrCreateUser(Guid familyId, string ownerId, string? name)
    {
        if (string.IsNullOrWhiteSpace(name))
            return null;

        var trimmed = name.Trim();
        if (_users.TryGetValue(trimmed, out var existing))
            return existing;

        var user = new User
        {
            Id = Guid.NewGuid(),
            FamilyId = familyId,
            OwnerId = ownerId,
            Email = $"{Guid.NewGuid():N}@local.afina",
            DisplayName = trimmed
        };

        _users[trimmed] = user;
        _createdUsers.Add(user);
        return user;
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
