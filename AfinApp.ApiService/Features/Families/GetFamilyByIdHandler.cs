using Mediator;
using AfinApp.Data.Shared;
using FluentValidation;
using AfinApp.ApiService.Features.Families.Requests;
using AfinApp.Data.Context;

namespace AfinApp.ApiService.Features.Families;

public class GetFamilyByIdHandler(IFamilyRelevantContext ctx) : IRequestHandler<GetFamilyByIdRequest, Result<FamilyResponse>>
{
    public async ValueTask<Result<FamilyResponse>> Handle(GetFamilyByIdRequest req, CancellationToken ct)
    {
        var item = await ctx.Families.FindAsync([req.Id], ct);
        return item != null
            ? item.ConvertToResponse()
            : new Error(ErrorType.NotFound, "Family.NotFound", "Not found");
    }
}