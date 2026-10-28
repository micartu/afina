using Mediator;
using AfinApp.Data.Shared;
using AfinApp.Data.Context;
using FluentValidation;
using AfinApp.ApiService.Features.Assets.Requests;

namespace AfinApp.ApiService.Features.Assets;

public class GetAssetByIdHandler(IAssetRelevantContext ctx) : IRequestHandler<GetAssetByIdRequest, Result<AssetResponse>>
{
    public async ValueTask<Result<AssetResponse>> Handle(GetAssetByIdRequest req, CancellationToken ct)
    {
        var item = await ctx.Assets.FindAsync([req.Id], ct);
        return item != null
            ? item.ConvertToResponse()
            : new Error(ErrorType.NotFound, "Asset.NotFound", "Not found");
    }
}