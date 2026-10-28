using AfinApp.ApiService.Features.AssetPrices;
using AfinApp.ApiService.Features.AssetPrices.Requests;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.AssetPrices;

public class GetAssetPriceByIdHandlerTests
{
    private readonly IAssetPriceRelevantContext _context = Substitute.For<IAssetPriceRelevantContext>();
    private readonly GetAssetPriceByIdHandler _handler;

    public GetAssetPriceByIdHandlerTests()
    {
        _handler = new GetAssetPriceByIdHandler(_context);
    }

    [Fact]
    public async Task Handle_WhenAssetPriceNotFound_ReturnsNotFoundError()
    {
        var id = Guid.NewGuid();
        _context.AssetPrices.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<AssetPrice?>((AssetPrice?)null));

        var result = await _handler.Handle(new GetAssetPriceByIdRequest(id), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("AssetPrice.NotFound");
    }

    [Fact]
    public async Task Handle_WhenAssetPriceExists_ReturnsAssetPriceResponse()
    {
        var date = DateTime.UtcNow;
        var assetPrice = new AssetPrice
        {
            Id = Guid.NewGuid(),
            AssetId = Guid.NewGuid(),
            Date = date,
            ClosePrice = 3500.50m
        };

        _context.AssetPrices.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<AssetPrice?>(assetPrice));

        var result = await _handler.Handle(new GetAssetPriceByIdRequest(assetPrice.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.Id.ShouldBe(assetPrice.Id);
        result.Value.AssetId.ShouldBe(assetPrice.AssetId);
        result.Value.Date.ShouldBe(date);
        result.Value.ClosePrice.ShouldBe(3500.50m);
    }
}
