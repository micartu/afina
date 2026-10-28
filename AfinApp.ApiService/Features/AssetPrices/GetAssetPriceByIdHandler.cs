using Mediator;
using AfinApp.Data.Shared;
using AfinApp.Data.Context;
using FluentValidation;
using AfinApp.ApiService.Features.AssetPrices.Requests;

namespace AfinApp.ApiService.Features.AssetPrices;

public class GetAssetPriceByIdHandler(IAssetPriceRelevantContext ctx) : IRequestHandler<GetAssetPriceByIdRequest, Result<AssetPriceResponse>>
{
    public async ValueTask<Result<AssetPriceResponse>> Handle(GetAssetPriceByIdRequest req, CancellationToken ct)
    {
        var item = await ctx.AssetPrices.FindAsync([req.Id], ct);
        return item != null
            ? item.ConvertToResponse()
            : new Error(ErrorType.NotFound, "AssetPrice.NotFound", "Not found");
    }
}