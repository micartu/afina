using AfinApp.Data.Context;
using AfinApp.ApiService.Features.Users;
using Mediator;
using Microsoft.EntityFrameworkCore;
using AfinApp.ApiService.Features.Families.Requests;

namespace AfinApp.ApiService.Features.Families;

public class GetAllFamiliesHandler(IFamilyRelevantContext ctx, IOwnerAccessor owner) : IRequestHandler<GetAllFamiliesRequest, IEnumerable<FamilyResponse>>
{
    public async ValueTask<IEnumerable<FamilyResponse>> Handle(GetAllFamiliesRequest req, CancellationToken ct)
    {
        if (owner.OwnerId is not { } ownerId)
            return [];

        var items = await ctx.Families
            .Where(f => f.OwnerId == ownerId)
            .ToListAsync(ct);
        return items.Select(x => x.ConvertToResponse());
    }
}
