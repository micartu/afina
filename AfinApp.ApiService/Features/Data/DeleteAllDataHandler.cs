using Mediator;
using Microsoft.EntityFrameworkCore;
using AfinApp.Data.Context;
using AfinApp.Data.Shared;
using AfinApp.ApiService.Features.Data.Requests;
using AfinApp.ApiService.Features.Users;

namespace AfinApp.ApiService.Features.Data;

/// <summary>
/// Removes every record of the signed-in caller.
///
/// Only the rows carrying the caller's <c>OwnerId</c> are touched, so the households of other
/// users of the same deployment keep their data. The reference tables (assets and their prices)
/// are shared and stay as they are; the holdings that point at the caller's accounts go away
/// together with those accounts.
///
/// Deletion order follows the foreign keys: transactions reference accounts, categories and
/// members, holdings reference accounts.
/// </summary>
public class DeleteAllDataHandler(IDataPurgeContext ctx, IOwnerAccessor owner)
    : IRequestHandler<DeleteAllDataRequest, Result<DeleteAllDataResponse>>
{
    public async ValueTask<Result<DeleteAllDataResponse>> Handle(DeleteAllDataRequest req, CancellationToken ct)
    {
        var ownership = owner.GetOwner();
        if (ownership is not { IsSuccess: true })
            return ownership.Error!;
        var ownerId = ownership.Value!;

        var accounts = await ctx.Accounts
            .Where(a => a.OwnerId == ownerId)
            .ToListAsync(ct);
        var accountIds = accounts.Select(a => a.Id).ToList();

        var transactions = await ctx.Transactions
            .Where(t => t.OwnerId == ownerId)
            .ToListAsync(ct);
        var categories = await ctx.Categories
            .Where(c => c.OwnerId == ownerId)
            .ToListAsync(ct);
        var members = await ctx.Users
            .Where(u => u.OwnerId == ownerId)
            .ToListAsync(ct);
        var families = await ctx.Families
            .Where(f => f.OwnerId == ownerId)
            .ToListAsync(ct);
        var holdings = accountIds.Count == 0
            ? []
            : await ctx.Holdings.Where(h => accountIds.Contains(h.AccountId)).ToListAsync(ct);

        // The records which point at the others go first: a category or an account that is still
        // referenced by a transaction cannot be removed.
        ctx.Transactions.RemoveRange(transactions);
        ctx.Holdings.RemoveRange(holdings);
        ctx.Accounts.RemoveRange(accounts);
        ctx.Categories.RemoveRange(categories);
        ctx.Users.RemoveRange(members);
        ctx.Families.RemoveRange(families);

        await ctx.SaveChangesAsync(ct);

        return new DeleteAllDataResponse(
            transactions.Count,
            holdings.Count,
            accounts.Count,
            categories.Count,
            members.Count,
            families.Count);
    }
}
