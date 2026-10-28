using Mediator;
using AfinApp.Data.Shared;
using AfinApp.Data.Context;
using FluentValidation;
using AfinApp.ApiService.Features.Holdings.Requests;

namespace AfinApp.ApiService.Features.Holdings;

public class GetHoldingByIdHandler(IHoldingRelevantContext ctx) : IRequestHandler<GetHoldingByIdRequest, Result<HoldingResponse>>
{
    public async ValueTask<Result<HoldingResponse>> Handle(GetHoldingByIdRequest req, CancellationToken ct)
    {
        var item = await ctx.Holdings.FindAsync([req.Id], ct);
        return item != null
            ? item.ConvertToResponse()
            : new Error(ErrorType.NotFound, "Holding.NotFound", "Not found");
    }
}