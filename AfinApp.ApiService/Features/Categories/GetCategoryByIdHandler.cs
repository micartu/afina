using Mediator;
using AfinApp.Data.Shared;
using AfinApp.Data.Context;
using FluentValidation;
using AfinApp.ApiService.Features.Categories.Requests;

namespace AfinApp.ApiService.Features.Categories;

public class GetCategoryByIdHandler(ICategoryRelevantContext ctx) : IRequestHandler<GetCategoryByIdRequest, Result<CategoryResponse>>
{
    public async ValueTask<Result<CategoryResponse>> Handle(GetCategoryByIdRequest req, CancellationToken ct)
    {
        var item = await ctx.Categories.FindAsync([req.Id], ct);
        return item != null
            ? item.ConvertToResponse()
            : new Error(ErrorType.NotFound, "Category.NotFound", "Not found");
    }
}