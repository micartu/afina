using Microsoft.EntityFrameworkCore;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;

namespace AfinApp.ApiService.Features.Users;

/// <summary>
/// Finds the family the caller belongs to, creating it (and the caller) on first use.
/// Family scoping lives here so every feature resolves it the same way.
/// </summary>
public interface IFamilyResolver
{
    Task<Guid> ResolveFamilyIdAsync(CancellationToken ct);
}

public sealed class FamilyResolver(IFamilyRelevantContext families, ICurrentUserAccessor currentUser)
    : IFamilyResolver
{
    public async Task<Guid> ResolveFamilyIdAsync(CancellationToken ct)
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
        {
            // the caller is new but the family is not: attach them to it
            if (!string.IsNullOrWhiteSpace(user.LookupKey))
            {
                families.Users.Add(new User
                {
                    Id = user.Id ?? Guid.NewGuid(),
                    FamilyId = anyFamily.Value,
                    Email = user.LookupKey!,
                    DisplayName = user.Name ?? user.LookupKey!
                });
                await families.SaveChangesAsync(ct);
            }

            return anyFamily.Value;
        }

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

        await families.SaveChangesAsync(ct);
        return family.Id;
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

public sealed class FamilyLookup(IFamilyRelevantContext families, ICurrentUserAccessor currentUser)
    : IFamilyLookup
{
    public async Task<Guid?> FindFamilyIdAsync(CancellationToken ct)
    {
        var user = currentUser.Get();
        if (string.IsNullOrWhiteSpace(user.LookupKey))
            return await families.Families.Select(f => (Guid?)f.Id).FirstOrDefaultAsync(ct);

        return await families.Users
            .Where(u => u.Email == user.LookupKey)
            .Select(u => (Guid?)u.FamilyId)
            .FirstOrDefaultAsync(ct);
    }
}
