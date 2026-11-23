using Mediator;
using AfinApp.Data.Shared;
using AfinApp.Data.Context;
using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Features.Categories.Requests;

namespace AfinApp.ApiService.Features.Categories;

public class DeleteCategoryHandler(ICategoryRelevantContext ctx, IOwnerAccessor owner) : IRequestHandler<DeleteCategoryRequest, Result>
{
    public async ValueTask<Result> Handle(DeleteCategoryRequest req, CancellationToken ct)
    {
        var item = await OwnedCategoryLookup.FindAsync(ctx, req.Id, owner, ct);
        if (item == null)
            return new Error(ErrorType.NotFound, "Category.NotFound", "Not found");
        ctx.Categories.Remove(item);
        await ctx.SaveChangesAsync(ct);
        return Result.Success();
    }
}
