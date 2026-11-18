using Mediator;
using Microsoft.EntityFrameworkCore;
using AfinApp.Data.Shared;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using AfinApp.ApiService.Features.Users.Requests;

namespace AfinApp.ApiService.Features.Users;

/// <summary>
/// Adds a family member without a Keycloak account: a household member who never signs in
/// still has to be attributable on a transaction.
/// </summary>
public class CreateUserHandler(IFamilyRelevantContext ctx, IFamilyResolver families)
    : IRequestHandler<CreateUserRequest, Result<UserResponse>>
{
    public async ValueTask<Result<UserResponse>> Handle(CreateUserRequest req, CancellationToken ct)
    {
        var familyId = await families.ResolveFamilyIdAsync(ct);
        var displayName = req.DisplayName.Trim();

        // a synthetic email keeps the family lookup unique when none was given
        var email = string.IsNullOrWhiteSpace(req.Email)
            ? $"{Guid.NewGuid():N}@local.afina"
            : req.Email.Trim();

        var users = await ctx.Users.ToListAsync(ct);
        var exists = users.Any(u => u.FamilyId == familyId && u.Email == email);
        if (exists)
            return new Error(ErrorType.Validation, "User.Exists", "A family member with this email already exists");

        var item = new User
        {
            Id = Guid.NewGuid(),
            FamilyId = familyId,
            Email = email,
            DisplayName = displayName
        };

        ctx.Users.Add(item);
        await ctx.SaveChangesAsync(ct);
        return item.ConvertToResponse();
    }
}
