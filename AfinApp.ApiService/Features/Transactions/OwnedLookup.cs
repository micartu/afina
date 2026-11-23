using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using AfinApp.ApiService.Features.Users;

namespace AfinApp.ApiService.Features.Transactions;

/// <summary>
/// <c>FindAsync</c> looks rows up by primary key and ignores their owner, so a user holding
/// somebody else's id could touch their data. Every handler that loads a single transaction
/// goes through here instead: a row owned by another user is simply not found.
/// </summary>
internal static class OwnedLookup
{
    public static async Task<Transaction?> FindTransactionAsync(
        ITransactionRelevantContext ctx, Guid id, IOwnerAccessor owner, CancellationToken ct)
    {
        var item = await ctx.Transactions.FindAsync([id], ct);
        return item is not null && item.OwnerId.IsOwnedBy(owner) ? item : null;
    }
}
