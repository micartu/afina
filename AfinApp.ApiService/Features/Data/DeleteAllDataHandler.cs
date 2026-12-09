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
/// The deletions are issued one table at a time, children first: transactions reference
/// accounts, categories and members, and holdings reference accounts. A single
/// <c>SaveChanges</c> is not enough — see <see cref="DetachForeignReferencesAsync"/> for the case
/// EF cannot sort on its own.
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

        var accountIds = ctx.Accounts
            .Where(a => a.OwnerId == ownerId)
            .Select(a => a.Id);
        var categoryIds = ctx.Categories
            .Where(c => c.OwnerId == ownerId)
            .Select(c => c.Id);
        var memberIds = ctx.Users
            .Where(u => u.OwnerId == ownerId)
            .Select(u => u.Id);

        await DetachForeignReferencesAsync(ownerId, accountIds, categoryIds, memberIds, ct);

        // 1. the rows which point at everything else
        var transactions = await ctx.Transactions
            .Where(t => t.OwnerId == ownerId)
            .ExecuteDeleteAsync(ct);
        var holdings = await ctx.Holdings
            .Where(h => accountIds.Contains(h.AccountId))
            .ExecuteDeleteAsync(ct);

        // 2. what the transactions were filed under, now unreferenced
        var accounts = await ctx.Accounts
            .Where(a => a.OwnerId == ownerId)
            .ExecuteDeleteAsync(ct);
        var categories = await ctx.Categories
            .Where(c => c.OwnerId == ownerId)
            .ExecuteDeleteAsync(ct);

        // 3. the household itself: members, then the family they belong to
        var members = await ctx.Users
            .Where(u => u.OwnerId == ownerId)
            .ExecuteDeleteAsync(ct);
        var families = await ctx.Families
            .Where(f => f.OwnerId == ownerId)
            .ExecuteDeleteAsync(ct);

        return new DeleteAllDataResponse(
            transactions,
            holdings,
            accounts,
            categories,
            members,
            families);
    }

    /// <summary>
    /// Clears the references other people's records hold on the rows about to be deleted.
    ///
    /// A transaction is owned by one user but may point at a category, an account or a member of
    /// somebody else — an import or a shared household does that, and every read hides those rows
    /// because they are filtered by <c>OwnerId</c>. They still hold the foreign key, so deleting
    /// the referenced category or member fails with <c>23503</c> and the whole wipe is refused.
    /// The rows of other owners are left in place and only lose the pointer: the reference is
    /// optional on all three columns, and a category or member which no longer exists cannot be
    /// shown to them either way.
    /// </summary>
    private async Task DetachForeignReferencesAsync(
        string ownerId,
        IQueryable<Guid> accountIds,
        IQueryable<Guid> categoryIds,
        IQueryable<Guid> memberIds,
        CancellationToken ct)
    {
        var foreign = ctx.Transactions.Where(t => t.OwnerId != ownerId);

        await foreign
            .Where(t => t.CategoryId != null && categoryIds.Contains(t.CategoryId.Value))
            .ExecuteUpdateAsync(s => s.SetProperty(t => t.CategoryId, (Guid?)null), ct);

        await foreign
            .Where(t => t.ActorUserId != null && memberIds.Contains(t.ActorUserId.Value))
            .ExecuteUpdateAsync(s => s.SetProperty(t => t.ActorUserId, (Guid?)null), ct);

        // the target of a transfer: AccountId cascades, TargetAccountId does not
        await foreign
            .Where(t => t.TargetAccountId != null && accountIds.Contains(t.TargetAccountId.Value))
            .ExecuteUpdateAsync(s => s.SetProperty(t => t.TargetAccountId, (Guid?)null), ct);
    }
}
