using Mediator;
using AfinApp.Data.Shared;
using AfinApp.Data.Context;
using AfinApp.ApiService.Features.Users;
using FluentValidation;
using AfinApp.Data.Entities;
using AfinApp.ApiService.Features.Categories.Requests;

namespace AfinApp.ApiService.Features.Categories;

public class CreateCategoryHandler(ICategoryRelevantContext ctx, IValidator<ICategoryRequest> val, IOwnerAccessor owner) : IRequestHandler<CreateCategoryRequest, Result<CategoryResponse>>
{
    public async ValueTask<Result<CategoryResponse>> Handle(CreateCategoryRequest req, CancellationToken ct)
    {
        if (!(await val.ValidateAsync(req, ct)).IsValid)
            return new Error(ErrorType.Validation, "Validation.Failed", "Validation failed");
        var ownership = owner.GetOwner();
        if (ownership is not { IsSuccess: true })
            return ownership.Error!;
        var ownerId = ownership.Value!;
        var item = new Category
        {
            Id = Guid.NewGuid(),
            OwnerId = ownerId,
            Name = req.Name,
            Type = req.Type,
            HexColor = req.HexColor
        };
        ctx.Categories.Add(item);
        await ctx.SaveChangesAsync(ct);
        return item.ConvertToResponse();
    }
}
