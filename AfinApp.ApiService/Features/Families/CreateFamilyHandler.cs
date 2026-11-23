using Mediator;
using AfinApp.Data.Shared;
using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Features.Families.Requests;
using FluentValidation;
using AfinApp.Data.Entities;
using AfinApp.Data.Context;

namespace AfinApp.ApiService.Features.Families;

public class CreateFamilyHandler(IFamilyRelevantContext ctx, IValidator<IFamilyRequest> val, IOwnerAccessor owner) : IRequestHandler<CreateFamilyRequest, Result<FamilyResponse>>
{
    public async ValueTask<Result<FamilyResponse>> Handle(CreateFamilyRequest req, CancellationToken ct)
    {
        if (!(await val.ValidateAsync(req, ct)).IsValid)
            return new Error(ErrorType.Validation, "Validation.Failed", "Validation failed");
        var ownership = owner.GetOwner();
        if (ownership is not { IsSuccess: true })
            return ownership.Error!;
        var ownerId = ownership.Value!;
        var item = new Family
        {
            Id = Guid.NewGuid(),
            OwnerId = ownerId,
            Name = req.Name
        };
        ctx.Families.Add(item);
        await ctx.SaveChangesAsync(ct);
        return item.ConvertToResponse();
    }
}
