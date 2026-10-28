using AfinApp.ApiService.Features.AssetPrices;
using AfinApp.ApiService.Features.AssetPrices.Requests;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.AssetPrices;

public class DeleteAssetPriceHandlerTests
{
    private readonly IAssetPriceRelevantContext _context = Substitute.For<IAssetPriceRelevantContext>();
    private readonly DeleteAssetPriceHandler _handler;

    public DeleteAssetPriceHandlerTests()
    {
        _handler = new DeleteAssetPriceHandler(_context);
    }

    [Fact]
    public async Task Handle_WhenAssetPriceDoesNotExist_ReturnsNotFound()
    {
        var id = Guid.NewGuid();
        _context.AssetPrices.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<AssetPrice?>((AssetPrice?)null));

        var result = await _handler.Handle(new DeleteAssetPriceRequest(id), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("AssetPrice.NotFound");
        await _context.DidNotReceive().SaveChangesAsync(Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Handle_WhenAssetPriceExists_RemovesAndSaves()
    {
        var assetPrice = new AssetPrice { Id = Guid.NewGuid(), AssetId = Guid.NewGuid(), Date = DateTime.UtcNow, ClosePrice = 3500.50m };
        _context.AssetPrices.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<AssetPrice?>(assetPrice));
        _context.SaveChangesAsync(Arg.Any<CancellationToken>())
            .Returns(Task.FromResult(1));

        var result = await _handler.Handle(new DeleteAssetPriceRequest(assetPrice.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        _context.AssetPrices.Received(1).Remove(assetPrice);
        await _context.Received(1).SaveChangesAsync(Arg.Any<CancellationToken>());
    }
}
