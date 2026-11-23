using Mediator;
using AfinApp.Data.Shared;
using AfinApp.Data.Context;
using AfinApp.ApiService.Features.Users;
using FluentValidation;
using AfinApp.ApiService.Features.Families.Requests;

namespace AfinApp.ApiService.Features.Families;

public class GetFamilyByIdHandler(IFamilyRelevantContext ctx, IOwnerAccessor owner) : IRequestHandler<GetFamilyByIdRequest, Result<FamilyResponse>>
{
    public async ValueTask<Result<FamilyResponse>> Handle(GetFamilyByIdRequest req, CancellationToken ct)
    {
        var item = await ctx.Families.FindAsync([req.Id], ct);
        return item != null && item.OwnerId.IsOwnedBy(owner)
            ? item.ConvertToResponse()
            : new Error(ErrorType.NotFound, "Family.NotFound", "Not found");
    }
}
