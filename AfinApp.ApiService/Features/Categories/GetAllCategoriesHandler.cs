using Mediator;
using AfinApp.Data.Context;
using Microsoft.EntityFrameworkCore;
using AfinApp.ApiService.Features.Categories.Requests;

namespace AfinApp.ApiService.Features.Categories;

public class GetAllCategoriesHandler(ICategoryRelevantContext ctx) : IRequestHandler<GetAllCategoriesRequest, IEnumerable<CategoryResponse>>
{
    public async ValueTask<IEnumerable<CategoryResponse>> Handle(GetAllCategoriesRequest req, CancellationToken ct)
    {
        var items = await ctx.Categories.ToListAsync(ct);
        return items.Select(x => x.ConvertToResponse());
    }
}
