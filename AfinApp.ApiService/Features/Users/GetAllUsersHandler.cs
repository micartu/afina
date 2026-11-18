using Mediator;
using Microsoft.EntityFrameworkCore;
using AfinApp.Data.Context;
using AfinApp.ApiService.Features.Users.Requests;

namespace AfinApp.ApiService.Features.Users;

/// <summary>
/// Lists the members of the caller's family, so a transaction can be attributed to any of them.
/// </summary>
public class GetAllUsersHandler(IFamilyRelevantContext ctx, IFamilyLookup families)
    : IRequestHandler<GetAllUsersRequest, IEnumerable<UserResponse>>
{
    public async ValueTask<IEnumerable<UserResponse>> Handle(GetAllUsersRequest req, CancellationToken ct)
    {
        // reading must not create anything: an unknown caller simply sees no members
        var familyId = await families.FindFamilyIdAsync(ct);
        if (familyId is not { } id)
            return [];

        var users = await ctx.Users.ToListAsync(ct);
        return users
            .Where(u => u.FamilyId == id)
            .OrderBy(u => u.DisplayName, StringComparer.CurrentCulture)
            .Select(x => x.ConvertToResponse());
    }
}
