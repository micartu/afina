using AfinApp.ApiService.Features.Transactions.Requests;
using AfinApp.ApiService.Features.Users;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using AfinApp.Data.Shared;
using Mediator;
using Microsoft.EntityFrameworkCore;

namespace AfinApp.ApiService.Features.Transactions;

/// <summary>
/// Imports the CSV export into the accounts of the current user.
///
/// The caller's family is resolved from the Keycloak subject (see <see cref="IOwnerAccessor"/>).
/// A user who has no family yet gets one of their own, so an import never lands on the accounts
/// of somebody else.
/// </summary>
public class ImportTransactionsHandler(
        ITransactionRelevantContext transactions,
        IAccountRelevantContext accounts,
        ICategoryRelevantContext categories,
        IFamilyResolver families,
        IOwnerAccessor owner
        ) : IRequestHandler<ImportTransactionsRequest, Result<ImportResult>>
{
    public async ValueTask<Result<ImportResult>> Handle(ImportTransactionsRequest req, CancellationToken ct)
    {
        var ownership = owner.GetOwner();
        if (ownership is not { IsSuccess: true })
            return ownership.Error!;
        var ownerId = ownership.Value!;

        var parsed = TransactionCsvParser.Parse(req.Csv);

        if (parsed.Rows.Count == 0 && parsed.Errors.Count > 0)
            return new ImportResult(0, 0, 0, parsed.Errors);

        var resolvedFamily = await families.ResolveFamilyIdAsync(ct);
        if (resolvedFamily is not { IsSuccess: true })
            return resolvedFamily.Error!;

        var familyId = resolvedFamily.Value!;
        var allErrors = new List<string>(parsed.Errors);

        // Only the caller's own data may be reused or de-duplicated against.
        var existingAccounts = await accounts.Accounts
            .Where(a => a.OwnerId == ownerId)
            .ToListAsync(ct);
        var existingCategories = await categories.Categories.ToListAsync(ct);
        var existingTransactions = await transactions.Transactions
            .Where(t => t.OwnerId == ownerId)
            .ToListAsync(ct);

        // The payee column names the family member who made the movement.
        var existingUsers = await accounts.Users
            .Where(u => u.OwnerId == ownerId)
            .ToListAsync(ct);

        var builder = new TransactionImportBuilder(existingAccounts, existingCategories, existingTransactions, existingUsers);
        var result = builder.Build(familyId, ownerId, parsed.Rows);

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

        // 'AccountType' / 'CreditLimit' rows change accounts that already exist: they are tracked
        // entities, so marking them modified is enough for SaveChanges to write the new type/limit.
        foreach (var account in builder.UpdatedAccounts)
            accounts.Accounts.Update(account);

        await transactions.SaveChangesAsync(ct);

        categories.Categories.AddRange(builder.CreatedCategories);
        await transactions.SaveChangesAsync(ct);

        transactions.Transactions.AddRange(builder.Transactions);
        await transactions.SaveChangesAsync(ct);

        allErrors.AddRange(result.Errors);

        return new ImportResult(result.Imported, result.Skipped, result.Transfers, allErrors, result.AccountsUpdated);
    }
}
