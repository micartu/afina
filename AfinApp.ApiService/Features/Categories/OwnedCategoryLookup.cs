using AfinApp.ApiService.Features.Users;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;

namespace AfinApp.ApiService.Features.Categories;

/// <summary>
/// <c>FindAsync</c> ignores ownership; categories are private per user, so single-row lookups
/// go through here and report another user's category as missing.
/// </summary>
internal static class OwnedCategoryLookup
{
    public static async Task<Category?> FindAsync(
        ICategoryRelevantContext ctx, Guid id, IOwnerAccessor owner, CancellationToken ct)
    {
        var item = await ctx.Categories.FindAsync([id], ct);
        return item is not null && item.OwnerId.IsOwnedBy(owner) ? item : null;
    }
}
