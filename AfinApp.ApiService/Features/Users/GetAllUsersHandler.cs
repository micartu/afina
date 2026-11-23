using Mediator;
using Microsoft.EntityFrameworkCore;
using AfinApp.Data.Context;
using AfinApp.ApiService.Features.Users.Requests;

namespace AfinApp.ApiService.Features.Users;

/// <summary>
/// Lists the caller's own family members, so a transaction can be attributed to any of them.
/// Members of other users' families are never returned.
/// </summary>
public class GetAllUsersHandler(IFamilyRelevantContext ctx, IOwnerAccessor owner)
    : IRequestHandler<GetAllUsersRequest, IEnumerable<UserResponse>>
{
    public async ValueTask<IEnumerable<UserResponse>> Handle(GetAllUsersRequest req, CancellationToken ct)
    {
        // reading must not create anything: an unknown caller simply sees no members
        if (owner.OwnerId is not { } ownerId)
            return [];

        var users = await ctx.Users
            .Where(u => u.OwnerId == ownerId)
            .ToListAsync(ct);

        return users
            .OrderBy(u => u.DisplayName, StringComparer.CurrentCulture)
            .Select(x => x.ConvertToResponse());
    }
}
