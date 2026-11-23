using Microsoft.EntityFrameworkCore;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using AfinApp.Data.Shared;

namespace AfinApp.ApiService.Features.Users;

/// <summary>
/// Finds the family the caller belongs to, creating it (and the caller) on first use.
/// Family scoping lives here so every feature resolves it the same way.
///
/// A family is private to the user who owns it. Two different users never share one: a caller
/// who has no family yet gets a family of their own instead of being attached to somebody
/// else's household.
///
/// Records written before ownership existed carry a placeholder owner
/// (<see cref="OwnerClaim.PlaceholderPrefix"/> + family id). The first signed-in member of such
/// a family claims them, and every row of that family is re-stamped with their subject.
/// </summary>
public interface IFamilyResolver
{
    /// <summary>Family id of the caller, creating the caller (and their family) when needed.</summary>
    Task<Result<Guid>> ResolveFamilyIdAsync(CancellationToken ct);
}

public sealed class FamilyResolver(
        IFamilyRelevantContext families,
        IAccountRelevantContext accounts,
        ICategoryRelevantContext categories,
        ITransactionRelevantContext transactions,
        ICurrentUserAccessor currentUser,
        IOwnerAccessor owner)
    : IFamilyResolver
{
    public async Task<Result<Guid>> ResolveFamilyIdAsync(CancellationToken ct)
    {
        var ownership = owner.GetOwner();
        if (ownership is not { IsSuccess: true })
            return ownership.Error!;

        var ownerId = ownership.Value!;
        var user = currentUser.Get();

        var caller = await FindCallerAsync(ownerId, user, ct);
        if (caller is not null)
        {
            // A family from before ownership existed is still owned by its placeholder: this is
            // the first request of a member of that household, so claim it for them.
            await OwnerClaim.ClaimAsync(
                families, accounts, categories, transactions, caller.FamilyId, ownerId, user, ct);
            return caller.FamilyId;
        }

        var family = new Family
        {
            Id = Guid.NewGuid(),
            Name = string.IsNullOrWhiteSpace(user.Name) ? "Family" : $"{user.Name}'s family",
            OwnerId = ownerId
        };
        families.Families.Add(family);

        families.Users.Add(new User
        {
            Id = user.Id ?? Guid.NewGuid(),
            FamilyId = family.Id,
            OwnerId = ownerId,
            KeycloakSubject = ownerId,
            Email = user.Email ?? string.Empty,
            DisplayName = user.Name ?? user.Email ?? "Me"
        });

        await families.SaveChangesAsync(ct);
        return family.Id;
    }

    /// <summary>
    /// The member row representing the signed-in caller, if they already have one. Besides the
    /// members they created themselves, this finds a pre-ownership family (see
    /// <see cref="OwnerClaim"/>) that lists the caller amongst its members.
    /// </summary>
    private async Task<User?> FindCallerAsync(string ownerId, CurrentUser user, CancellationToken ct)
    {
        // Members added by this caller (import payees, manual members) share the caller's OwnerId.
        var candidates = await families.Users
            .Where(u => u.OwnerId == ownerId)
            .ToListAsync(ct);

        if (candidates.FirstOrDefault(u => u.KeycloakSubject == ownerId) is { } known)
            return known;

        // A family from before ownership existed: one household with its seeded member list.
        // Adopt it only when the caller is one of its members.
        if (await OwnerClaim.FindUnclaimedMemberAsync(families, user, ct) is { } unclaimed)
            return unclaimed;

        return candidates.FirstOrDefault(u => u.Id == user.Id)
               ?? candidates.FirstOrDefault(u =>
                   !string.IsNullOrEmpty(user.Email) &&
                   string.Equals(u.Email, user.Email, StringComparison.OrdinalIgnoreCase));
    }
}

/// <summary>
/// Takes ownership of data written before the ownership columns existed.
///
/// The migration that adds the columns cannot know the Keycloak subject of anybody (it is not
/// stored anywhere), so it stamps the family — and everything reachable from it — with
/// <c>owner:&lt;family id&gt;</c>. The first request from a signed-in member of that family
/// replaces the placeholder with their real subject across every owned table.
/// </summary>
internal static class OwnerClaim
{
    public const string PlaceholderPrefix = "owner:";

    public static bool IsPlaceholder(string ownerId) =>
        ownerId.StartsWith(PlaceholderPrefix, StringComparison.Ordinal);

    /// <summary>The member row of the caller inside an unclaimed family, if there is one.</summary>
    public static async Task<User?> FindUnclaimedMemberAsync(
        IFamilyRelevantContext families, CurrentUser user, CancellationToken ct)
    {
        if (string.IsNullOrWhiteSpace(user.Email))
            return null;

        var email = user.Email.Trim();
        var unclaimed = await families.Families
            .Where(f => f.OwnerId.StartsWith(PlaceholderPrefix))
            .Select(f => f.Id)
            .ToListAsync(ct);

        if (unclaimed.Count == 0)
            return null;

        var members = await families.Users
            .Where(u => unclaimed.Contains(u.FamilyId))
            .ToListAsync(ct);

        return members.FirstOrDefault(u =>
            string.Equals(u.Email, email, StringComparison.OrdinalIgnoreCase));
    }

    /// <summary>
    /// Re-stamps every row of <paramref name="familyId"/> when the family is still owned by the
    /// placeholder. The caller's own member row also receives their Keycloak subject, so later
    /// requests find their family directly.
    /// </summary>
    public static async Task ClaimAsync(
        IFamilyRelevantContext families,
        IAccountRelevantContext accounts,
        ICategoryRelevantContext categories,
        ITransactionRelevantContext transactions,
        Guid familyId,
        string ownerId,
        CurrentUser user,
        CancellationToken ct)
    {
        var placeholder = PlaceholderPrefix + familyId;
        var family = await families.Families.FindAsync([familyId], ct);
        if (family is null || family.OwnerId != placeholder)
            return;

        family.OwnerId = ownerId;

        var members = await families.Users.Where(u => u.FamilyId == familyId).ToListAsync(ct);
        foreach (var member in members)
        {
            member.OwnerId = ownerId;
            if (string.IsNullOrEmpty(member.KeycloakSubject) &&
                !string.IsNullOrEmpty(user.Email) &&
                string.Equals(member.Email, user.Email, StringComparison.OrdinalIgnoreCase))
                member.KeycloakSubject = ownerId;
        }

        var familyAccounts = await accounts.Accounts
            .Where(a => a.FamilyId == familyId && a.OwnerId == placeholder)
            .ToListAsync(ct);
        foreach (var account in familyAccounts)
            account.OwnerId = ownerId;

        var familyTransactions = await transactions.Transactions
            .Where(t => t.OwnerId == placeholder)
            .ToListAsync(ct);
        foreach (var transaction in familyTransactions)
            transaction.OwnerId = ownerId;

        var familyCategories = await categories.Categories
            .Where(c => c.OwnerId == placeholder)
            .ToListAsync(ct);
        foreach (var category in familyCategories)
            category.OwnerId = ownerId;

        await families.SaveChangesAsync(ct);
    }
}

/// <summary>
/// Maps a user to the family it belongs to without writing to the database,
/// used when reading only.
/// </summary>
public interface IFamilyLookup
{
    Task<Guid?> FindFamilyIdAsync(CancellationToken ct);
}

public sealed class FamilyLookup(IFamilyRelevantContext families, IOwnerAccessor owner)
    : IFamilyLookup
{
    public async Task<Guid?> FindFamilyIdAsync(CancellationToken ct)
    {
        if (owner.OwnerId is not { } ownerId)
            return null;

        return await families.Families
            .Where(f => f.OwnerId == ownerId)
            .Select(f => (Guid?)f.Id)
            .FirstOrDefaultAsync(ct);
    }
}
