using Mediator;
using AfinApp.Data.Shared;
using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Features.Families.Requests;
using FluentValidation;
using AfinApp.Data.Context;

namespace AfinApp.ApiService.Features.Families;

public class UpdateFamilyHandler(IFamilyRelevantContext ctx, IValidator<IFamilyRequest> val, IOwnerAccessor owner) : IRequestHandler<UpdateFamilyRequest, Result<FamilyResponse>>
{
    public async ValueTask<Result<FamilyResponse>> Handle(UpdateFamilyRequest req, CancellationToken ct)
    {
        if (!(await val.ValidateAsync(req, ct)).IsValid)
            return new Error(ErrorType.Validation, "Validation.Failed", "Validation failed");
        var item = await ctx.Families.FindAsync([req.Id], ct);
        if (item == null || !item.OwnerId.IsOwnedBy(owner))
            return new Error(ErrorType.NotFound, "Family.NotFound", "Not found");
        item.Name = req.Name;
        await ctx.SaveChangesAsync(ct);
        return item.ConvertToResponse();
    }
}
