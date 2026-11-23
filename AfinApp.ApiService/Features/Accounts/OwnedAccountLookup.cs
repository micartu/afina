using AfinApp.ApiService.Features.Users;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;

namespace AfinApp.ApiService.Features.Accounts;

/// <summary>
/// <c>FindAsync</c> ignores ownership; accounts are private per user, so single-row lookups go
/// through here and report another user's account as missing.
/// </summary>
internal static class OwnedAccountLookup
{
    public static async Task<Account?> FindAsync(
        IAccountRelevantContext ctx, Guid id, IOwnerAccessor owner, CancellationToken ct)
    {
        var item = await ctx.Accounts.FindAsync([id], ct);
        return item is not null && item.OwnerId.IsOwnedBy(owner) ? item : null;
    }
}
