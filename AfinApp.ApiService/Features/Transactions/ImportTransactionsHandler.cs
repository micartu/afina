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
        IFamilyResolver families
        ) : IRequestHandler<ImportTransactionsRequest, Result<ImportResult>>
{
    public async ValueTask<Result<ImportResult>> Handle(ImportTransactionsRequest req, CancellationToken ct)
    {
        var parsed = TransactionCsvParser.Parse(req.Csv);

        if (parsed.Rows.Count == 0 && parsed.Errors.Count > 0)
            return new ImportResult(0, 0, 0, parsed.Errors);

        var familyId = await families.ResolveFamilyIdAsync(ct);
        var allErrors = new List<string>(parsed.Errors);

        var existingAccounts = await accounts.Accounts
            .Where(a => a.FamilyId == familyId)
            .ToListAsync(ct);
        var existingCategories = await categories.Categories.ToListAsync(ct);
        var existingTransactions = await transactions.Transactions.ToListAsync(ct);

        // The payee column names the family member who made the movement.
        var existingUsers = await accounts.Users
            .Where(u => u.FamilyId == familyId)
            .ToListAsync(ct);

        var builder = new TransactionImportBuilder(existingAccounts, existingCategories, existingTransactions, existingUsers);
        var result = builder.Build(familyId, parsed.Rows);

        // Accounts, categories and the family members named by the payee column have to be in
        // place before the transactions that reference them. EF normally infers that order from
        // navigation properties, but everything here is referenced by FK value only, so each
        // group gets its own SaveChanges. Accounts and users share the first one: they do not
        // reference each other, and the account SaveChanges is what persists the family.
        //
        // (All the interfaces below resolve to the same scoped AfinAppContext, which is why a
        // second AddRange on another interface is a no-op: the entities are tracked already.)
        accounts.Accounts.AddRange(builder.CreatedAccounts);
        transactions.Users.AddRange(builder.CreatedUsers);
        await transactions.SaveChangesAsync(ct);

        categories.Categories.AddRange(builder.CreatedCategories);
        await transactions.SaveChangesAsync(ct);

        transactions.Transactions.AddRange(builder.Transactions);
        await transactions.SaveChangesAsync(ct);

        allErrors.AddRange(result.Errors);

        return new ImportResult(result.Imported, result.Skipped, result.Transfers, allErrors);
    }
}
