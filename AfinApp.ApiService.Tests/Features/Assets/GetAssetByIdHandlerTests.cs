using AfinApp.ApiService.Features.Assets;
using AfinApp.ApiService.Features.Assets.Requests;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Assets;

public class GetAssetByIdHandlerTests
{
    private readonly IAssetRelevantContext _context = Substitute.For<IAssetRelevantContext>();
    private readonly GetAssetByIdHandler _handler;

    public GetAssetByIdHandlerTests()
    {
        _handler = new GetAssetByIdHandler(_context);
    }

    [Fact]
    public async Task Handle_WhenAssetNotFound_ReturnsNotFoundError()
    {
        var id = Guid.NewGuid();
        _context.Assets.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Asset?>((Asset?)null));

        var result = await _handler.Handle(new GetAssetByIdRequest(id), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Asset.NotFound");
    }

    [Fact]
    public async Task Handle_WhenAssetExists_ReturnsAssetResponse()
    {
        var asset = new Asset
        {
            Id = Guid.NewGuid(),
            Ticker = "AAPL",
            Name = "Apple Inc.",
            AssetType = AssetType.Stock
        };

        _context.Assets.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Asset?>(asset));

        var result = await _handler.Handle(new GetAssetByIdRequest(asset.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.Id.ShouldBe(asset.Id);
        result.Value.Ticker.ShouldBe("AAPL");
        result.Value.Name.ShouldBe("Apple Inc.");
        result.Value.AssetType.ShouldBe(AssetType.Stock);
    }
}
