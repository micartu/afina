using AfinApp.ApiService.Features.Transactions.Requests;
using AfinApp.ApiService.Features.Users;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using AfinApp.Data.Shared;
using Mediator;
using Microsoft.EntityFrameworkCore;

namespace AfinApp.ApiService.Features.Transactions;

/// <summary>
/// Imports the CSV export into the accounts of the current user's family.
///
/// The caller's family is resolved from the Keycloak e-mail claim. When the user is not known
/// to the database yet, an existing family is used (or one is created) so the import still lands
/// on a consistent set of accounts.
/// </summary>
public class ImportTransactionsHandler(
        ITransactionRelevantContext transactions,
        IAccountRelevantContext accounts,
        ICategoryRelevantContext categories,
        IFamilyRelevantContext families,
        ICurrentUserAccessor currentUser
        ) : IRequestHandler<ImportTransactionsRequest, Result<ImportResult>>
{
    public async ValueTask<Result<ImportResult>> Handle(ImportTransactionsRequest req, CancellationToken ct)
    {
        var parsed = TransactionCsvParser.Parse(req.Csv);

        if (parsed.Rows.Count == 0 && parsed.Errors.Count > 0)
            return new ImportResult(0, 0, 0, parsed.Errors);

        var familyId = await ResolveFamilyId(ct);
        var allErrors = new List<string>(parsed.Errors);

        var existingAccounts = await accounts.Accounts
            .Where(a => a.FamilyId == familyId)
            .ToListAsync(ct);
        var existingCategories = await categories.Categories.ToListAsync(ct);
        var existingTransactions = await transactions.Transactions.ToListAsync(ct);

        var builder = new TransactionImportBuilder(existingAccounts, existingCategories, existingTransactions);
        var result = builder.Build(familyId, parsed.Rows);

        // New accounts and categories have to hit the database before the transactions that
        // reference them. EF normally infers this from the navigation properties, but the
        // graph here only sets the FK *values* (no navigations), so it would otherwise insert
        // the transactions first and fail with FK_Transactions_Accounts_AccountId.
        accounts.Accounts.AddRange(builder.CreatedAccounts);
        await transactions.SaveChangesAsync(ct);

        categories.Categories.AddRange(builder.CreatedCategories);
        await transactions.SaveChangesAsync(ct);

        transactions.Transactions.AddRange(builder.Transactions);
        await transactions.SaveChangesAsync(ct);

        allErrors.AddRange(result.Errors);

        return new ImportResult(result.Imported, result.Skipped, result.Transfers, allErrors);
    }

    private async ValueTask<Guid> ResolveFamilyId(CancellationToken ct)
    {
        var user = currentUser.Get();

        if (!string.IsNullOrWhiteSpace(user.LookupKey))
        {
            var existingUser = await families.Users
                .Where(u => u.Email == user.LookupKey)
                .Select(u => (Guid?)u.FamilyId)
                .FirstOrDefaultAsync(ct);

            if (existingUser.HasValue)
                return existingUser.Value;
        }

        var anyFamily = await families.Families.Select(f => (Guid?)f.Id).FirstOrDefaultAsync(ct);
        if (anyFamily.HasValue)
            return anyFamily.Value;

        var family = new Family { Id = Guid.NewGuid(), Name = user.Name ?? "Family" };
        families.Families.Add(family);

        if (!string.IsNullOrWhiteSpace(user.LookupKey))
        {
            families.Users.Add(new User
            {
                Id = user.Id ?? Guid.NewGuid(),
                FamilyId = family.Id,
                Email = user.LookupKey!,
                DisplayName = user.Name ?? user.LookupKey!
            });
        }

        return family.Id;
    }
}
