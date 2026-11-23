using Mediator;
using AfinApp.Data.Shared;
using AfinApp.Data.Context;
using AfinApp.ApiService.Features.Users;
using FluentValidation;
using AfinApp.ApiService.Features.Categories.Requests;

namespace AfinApp.ApiService.Features.Categories;

public class UpdateCategoryHandler(ICategoryRelevantContext ctx, IValidator<ICategoryRequest> val, IOwnerAccessor owner) : IRequestHandler<UpdateCategoryRequest, Result<CategoryResponse>>
{
    public async ValueTask<Result<CategoryResponse>> Handle(UpdateCategoryRequest req, CancellationToken ct)
    {
        if (!(await val.ValidateAsync(req, ct)).IsValid)
            return new Error(ErrorType.Validation, "Validation.Failed", "Validation failed");
        var item = await OwnedCategoryLookup.FindAsync(ctx, req.Id, owner, ct);
        if (item == null)
            return new Error(ErrorType.NotFound, "Category.NotFound", "Not found");
        item.Name = req.Name;
        item.Type = req.Type;
        item.HexColor = req.HexColor;
        await ctx.SaveChangesAsync(ct);
        return item.ConvertToResponse();
    }
}
