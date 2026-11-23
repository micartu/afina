using Mediator;
using AfinApp.ApiService.Features.Users;
using AfinApp.Data.Context;
using Microsoft.EntityFrameworkCore;
using AfinApp.ApiService.Features.Categories.Requests;

namespace AfinApp.ApiService.Features.Categories;

public class GetAllCategoriesHandler(ICategoryRelevantContext ctx, IOwnerAccessor owner) : IRequestHandler<GetAllCategoriesRequest, IEnumerable<CategoryResponse>>
{
    public async ValueTask<IEnumerable<CategoryResponse>> Handle(GetAllCategoriesRequest req, CancellationToken ct)
    {
        if (owner.OwnerId is not { } ownerId)
            return [];

        var items = await ctx.Categories
            .Where(c => c.OwnerId == ownerId)
            .ToListAsync(ct);
        return items.Select(x => x.ConvertToResponse());
    }
}
