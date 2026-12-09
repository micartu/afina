using Mediator;
using Microsoft.EntityFrameworkCore;
using AfinApp.Data.Shared;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using AfinApp.ApiService.Features.Users.Requests;

namespace AfinApp.ApiService.Features.Users;

/// <summary>
/// Adds a family member without a Keycloak account: a household member who never signs in
/// still has to be attributable on a transaction. The member belongs to the caller and is only
/// ever visible to the caller (<see cref="User.OwnerId"/>).
/// </summary>
public class CreateUserHandler(IFamilyRelevantContext ctx, IFamilyResolver families, IOwnerAccessor owner)
    : IRequestHandler<CreateUserRequest, Result<UserResponse>>
{
    public async ValueTask<Result<UserResponse>> Handle(CreateUserRequest req, CancellationToken ct)
    {
        var ownership = owner.GetOwner();
        if (ownership is not { IsSuccess: true })
            return ownership.Error!;
        var ownerId = ownership.Value!;

        var resolved = await families.ResolveFamilyIdAsync(ct);
        if (resolved is not { IsSuccess: true })
            return resolved.Error!;

        var familyId = resolved.Value!;
        var displayName = req.DisplayName.Trim();

        // a synthetic email keeps the family lookup unique when none was given
        var email = string.IsNullOrWhiteSpace(req.Email)
            ? $"{Guid.NewGuid():N}@local.afina"
            : req.Email.Trim();

        // A client that already stamped this id on its own records (see CreateUserRequest.Id) is
        // retrying a push it cannot tell apart from a fresh one: answer with the member it meant
        // instead of failing, so the transactions pointing at it can be accepted too. Checked
        // before the email rule below, which the retried member itself would trip.
        if (req.Id is { } requested && requested != Guid.Empty)
        {
            var existing = await ctx.Users.FirstOrDefaultAsync(u => u.Id == requested, ct);
            if (existing is not null)
                return existing.OwnerId == ownerId
                    ? existing.ConvertToResponse()
                    : new Error(ErrorType.Validation, "Validation.Failed", "That family member id is already in use");
        }

        var exists = await ctx.Users.AnyAsync(
            u => u.FamilyId == familyId && u.Email == email, ct);
        if (exists)
            return new Error(ErrorType.Validation, "User.Exists", "A family member with this email already exists");

        var item = new User
        {
            Id = req.Id is { } id && id != Guid.Empty ? id : Guid.NewGuid(),
            FamilyId = familyId,
            OwnerId = ownerId,
            Email = email,
            DisplayName = displayName
        };

        ctx.Users.Add(item);
        await ctx.SaveChangesAsync(ct);
        return item.ConvertToResponse();
    }
}
