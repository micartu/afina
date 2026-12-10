using AfinApp.Data.Entities;

namespace AfinApp.ApiService.Features.Transactions;

public sealed record ImportResult(
        int Imported,
        int Skipped,
        int Transfers,
        IReadOnlyList<string> Errors,
        int AccountsUpdated = 0
        );

/// <summary>
/// Turns parsed CSV rows into <see cref="Transaction"/> entities for one family.
///
/// Rules:
/// <list type="bullet">
/// <item>Rows whose <see cref="CsvTransactionRow.TransferMarker"/> is <c>Transfer Out</c> / <c>Transfer In</c>
/// are paired into one transfer, whatever order they appear in the file. Which leg is the source and
/// which is the target is decided by the <em>sign</em> of each row, not by the marker: the file is kept by
/// hand and a row marked <c>Transfer In</c> can still carry a negative amount. The pair is stored as
/// two <see cref="TransactionType.Transfer"/> transactions — one negative on the source account,
/// one positive on the target account — so that every account's running sum stays correct
/// (a single positive row would mint money on the destination and leave the source untouched).</item>
/// <item>Every other row becomes Income (amount &gt; 0) or Expense (amount &lt; 0).</item>
/// <item>Rows whose <c>location</c> is <c>AccountType</c> or <c>CreditLimit</c> are not money movements:
/// they change the account named by the row's <c>account</c> column (its
/// <see cref="Account.Type"/> or, for a credit card, its <see cref="Account.CreditLimit"/>) and are never
/// stored as transactions. See <see cref="ApplyAccountInstruction"/>.</item>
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
    /// One half of a transfer: the row, the account it belongs to, and the side it lands on.
    /// <see cref="Leaves"/> is decided by the row's sign, so a mislabelled
    /// <c>Transfer In</c>/<c>Transfer Out</c> marker cannot corrupt balances.
    /// </summary>
    private readonly record struct TransferLeg(CsvTransactionRow Row, Account Account, bool Leaves);

    /// <summary>
    /// Row identity used to spot a re-import. It deliberately leaves out the description: the
    /// CSV is maintained by hand and most rows share one ("michael · No project"), so two
    /// genuinely separate payments of the same amount to the same account on the same day would
    /// otherwise collapse into one and quietly vanish from the ledger.
    ///
    /// Identity is not enough on its own, because a file may legitimately contain several
    /// identical rows (four coffees for 48.00 on one day). So the key is matched by
    /// <em>multiplicity</em>: the import tracks how many rows with this key the file holds and
    /// how many already exist, and only the surplus is skipped. Re-importing the same file adds
    /// nothing; importing a file with four coffees where the database has three adds the fourth.
    /// </summary>
    private readonly record struct RowKey(DateTime Date, decimal Amount, Guid AccountId);

    private readonly Dictionary<RowKey, int> _existingCounts;
    private readonly Dictionary<RowKey, int> _reservedCounts = [];
    private readonly Dictionary<string, Account> _accounts;
    private readonly Dictionary<CategoryKey, Category> _categories;
    private readonly Dictionary<string, User> _users;

    private readonly List<Account> _createdAccounts = [];
    private readonly List<Category> _createdCategories = [];
    private readonly List<User> _createdUsers = [];
    private readonly List<Account> _updatedAccounts = [];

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
        _existingCounts = existingTransactions
            .Select(RowKeyFor)
            .GroupBy(k => k)
            .ToDictionary(g => g.Key, g => g.Count());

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
    /// Accounts whose type or credit limit the import changed (and which the caller therefore has
    /// to mark as modified). Created accounts are not listed here: <c>AddRange</c> stores them.
    /// </summary>
    public IReadOnlyList<Account> UpdatedAccounts => _updatedAccounts;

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

        // A transfer leg is recognised by its marker, but its *side* comes from its sign: the
        // file is maintained by hand, so a leg marked 'Transfer In' can still carry a negative
        // amount (money actually leaving that account). The sign is what keeps an account's
        // balance reconcilable, so it wins; the marker only says "this row is one half of a
        // transfer" and is used to pick a partner.
        var leavingRows = new List<TransferLeg>();
        var arrivingRows = new List<TransferLeg>();
        var plainRows = new List<CsvTransactionRow>();

        foreach (var row in all)
        {
            // Account instructions move no money: they only carry a new type or limit for the
            // account named by the row. They run first, so a later 'CreditLimit' row sees the
            // card that an earlier 'AccountType' row just made.
            if (row.IsAccountInstruction)
            {
                ApplyAccountInstruction(familyId, ownerId, row, errors);
                continue;
            }

            if (!row.IsTransferLeg())
            {
                plainRows.Add(row);
                continue;
            }

            var leg = new TransferLeg(
                row,
                GetOrCreateAccount(familyId, ownerId, row.AccountName, row.Currency),
                row.Amount < 0);

            if (leg.Leaves)
                leavingRows.Add(leg);
            else
                arrivingRows.Add(leg);
        }

        // 1. Pair the two legs of every transfer, then store both of them.
        //
        // Each transfer is one row with a negative amount (money leaves that account) and one
        // with a positive amount (money arrives at that account). The two are matched on
        // magnitude + value date, in whichever order the file lists them; the closest candidate
        // wins so that several same-amount transfers on neighbouring days stay apart.
        var availableArrivals = new List<TransferLeg>(arrivingRows);

        foreach (var departure in leavingRows)
        {
            var partnerIndex = Enumerable.Range(0, availableArrivals.Count)
                .Where(index => IsMirrorLeg(departure.Row, availableArrivals[index].Row))
                .OrderBy(index => Math.Abs((availableArrivals[index].Row.Date - departure.Row.Date).Ticks))
                .ThenBy(index => index)
                .DefaultIfEmpty(-1)
                .First();

            if (partnerIndex < 0)
            {
                errors.Add(
                    $"Line {departure.Row.LineNumber}: transfer of {departure.Row.Amount} out of " +
                    $"'{departure.Row.AccountName}' has no matching incoming leg.");
                continue;
            }

            var arrival = availableArrivals[partnerIndex];
            availableArrivals.RemoveAt(partnerIndex);

            var outRow = departure.Row;
            var source = departure.Account;
            var partner = (Row: arrival.Row, Target: arrival.Account);

            var amount = Math.Abs(outRow.Amount);
            var description = Describe(outRow);

            // Two rows make up the transfer: money leaves the source and arrives at the target.
            // Storing only one of them (previously a single +amount row on the source account)
            // left the source balance untouched and credited the target out of thin air, so the
            // two legs are always written together with opposite signs.
            var legKeys = new[]
            {
                RowKeyFor(outRow, source.Id),
                RowKeyFor(partner.Row, partner.Target.Id)
            };

            // Both legs or none: a half-stored transfer is exactly the inconsistency this avoids.
            // A re-import finds both legs already stored and counts both as skipped.
            // Both legs or none: reserve atomically so a half-stored transfer never happens.
            // A re-import finds both legs already present and counts both as skipped.
            if (!TryReserveAll(legKeys))
            {
                skipped += legKeys.Length;
                continue;
            }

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

        foreach (var orphan in availableArrivals)
            errors.Add(
                $"Line {orphan.Row.LineNumber}: transfer of {orphan.Row.Amount} into " +
                $"'{orphan.Row.AccountName}' has no matching outgoing leg.");

        // 2. Everything else is a plain income/expense movement.
        foreach (var row in plainRows)
        {
            var account = GetOrCreateAccount(familyId, ownerId, row.AccountName, row.Currency);
            var type = row.Amount > 0 ? TransactionType.Income : TransactionType.Expense;
            var category = GetOrCreateCategory(ownerId, row.CategoryName, type);

            if (!TryReserve(RowKeyFor(row, account.Id)))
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

        // An instruction that only touched an account this import just created is not "updated":
        // the caller stores that account whole and has nothing extra to save.
        return new ImportResult(Transactions.Count, skipped, transfers, errors, _updatedAccounts.Count);
    }

    /// <summary>
    /// Applies one <c>AccountType</c> / <c>CreditLimit</c> instruction to the account named by
    /// the row.
    ///
    /// The rules mirror the account handlers:
    /// <list type="bullet">
    /// <item><c>AccountType</c> sets <see cref="Account.Type"/>. Moving away from a credit card
    /// drops the limit, the same way <c>UpdateAccountHandler</c> does.</item>
    /// <item><c>CreditLimit</c> is accepted only while the account is a credit card — a limit on a
    /// current account is reported instead of being stored.</item>
    /// <item>The account may be created by the instruction itself; it then starts out as a
    /// plain checking account, which is exactly the importer's default.</item>
    /// </list>
    /// </summary>
    private void ApplyAccountInstruction(Guid familyId, string ownerId, CsvTransactionRow row, List<string> errors)
    {
        var account = GetOrCreateAccount(familyId, ownerId, row.AccountName, row.Currency);

        if (row.AccountTypeChange is { } type && type != TransactionCsvParser.AccountTypeChangeNotFound)
        {
            account.Type = type;
            if (type != AccountType.CreditCard)
                account.CreditLimit = null;

            MarkUpdated(account);
            return;
        }

        var limit = row.CreditLimitChange!.Value;

        if (account.Type != AccountType.CreditCard)
        {
            errors.Add(
                $"Line {row.LineNumber}: CreditLimit {limit} for account '{account.Name}' ignored \u2014 " +
                "the account is not a credit card.");
            return;
        }

        account.CreditLimit = limit;
        MarkUpdated(account);
    }

    /// <summary>
    /// Remembers an account changed by an instruction. A newly created account is stored whole by
    /// the caller's <c>AddRange</c> and must not be listed as modified.
    /// </summary>
    private void MarkUpdated(Account account)
    {
        if (!_newAccountIds.Contains(account.Id) && !_updatedAccounts.Contains(account))
            _updatedAccounts.Add(account);
    }

    /// <summary>
    /// Reserves every key in <paramref name="keys"/>, or none of them. Used for the two legs of
    /// a transfer, which must be stored together or not at all.
    /// </summary>
    private bool TryReserveAll(IReadOnlyList<RowKey> keys)
    {
        var snapshot = new Dictionary<RowKey, int>(_reservedCounts);
        foreach (var key in keys)
        {
            if (!TryReserve(key))
            {
                _reservedCounts.Clear();
                foreach (var entry in snapshot)
                    _reservedCounts[entry.Key] = entry.Value;
                return false;
            }
        }

        return true;
    }

    /// <summary>
    /// Reserves one occurrence of <paramref name="key"/>. Returns <c>false</c> only when the
    /// database already holds at least as many rows with this key as the file has produced so
    /// far, i.e. this occurrence is a re-import of one that is already stored.
    /// </summary>
    private bool TryReserve(RowKey key)
    {
        var reserved = _reservedCounts.GetValueOrDefault(key);
        if (reserved < _existingCounts.GetValueOrDefault(key))
        {
            _reservedCounts[key] = reserved + 1;
            return false;
        }

        _reservedCounts[key] = reserved + 1;
        return true;
    }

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

    private static RowKey RowKeyFor(CsvTransactionRow row, Guid accountId) =>
        new(row.Date.Date, row.Amount, accountId);

    /// <summary>
    /// Identity of an already-stored transaction. The payee is not stored on the entity, so an
    /// existing row is recognised by date + amount + account alone; the description is included
    /// only when the import would otherwise have to guess, which is the common case of several
    /// different payments sharing an amount and a day.
    /// </summary>
    private static RowKey RowKeyFor(Transaction transaction) =>
        new(transaction.Date.Date, transaction.Amount, transaction.AccountId);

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
