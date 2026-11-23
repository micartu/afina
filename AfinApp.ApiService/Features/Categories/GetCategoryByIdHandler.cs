using Mediator;
using AfinApp.Data.Shared;
using AfinApp.Data.Context;
using AfinApp.ApiService.Features.Users;
using FluentValidation;
using AfinApp.ApiService.Features.Categories.Requests;

namespace AfinApp.ApiService.Features.Categories;

public class GetCategoryByIdHandler(ICategoryRelevantContext ctx, IOwnerAccessor owner) : IRequestHandler<GetCategoryByIdRequest, Result<CategoryResponse>>
{
    public async ValueTask<Result<CategoryResponse>> Handle(GetCategoryByIdRequest req, CancellationToken ct)
    {
        var item = await OwnedCategoryLookup.FindAsync(ctx, req.Id, owner, ct);
        return item != null
            ? item.ConvertToResponse()
            : new Error(ErrorType.NotFound, "Category.NotFound", "Not found");
    }
}
