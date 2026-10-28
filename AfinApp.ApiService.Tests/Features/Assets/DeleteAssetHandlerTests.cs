using AfinApp.ApiService.Features.Assets;
using AfinApp.ApiService.Features.Assets.Requests;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Assets;

public class DeleteAssetHandlerTests
{
    private readonly IAssetRelevantContext _context = Substitute.For<IAssetRelevantContext>();
    private readonly DeleteAssetHandler _handler;

    public DeleteAssetHandlerTests()
    {
        _handler = new DeleteAssetHandler(_context);
    }

    [Fact]
    public async Task Handle_WhenAssetDoesNotExist_ReturnsNotFound()
    {
        var id = Guid.NewGuid();
        _context.Assets.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Asset?>((Asset?)null));

        var result = await _handler.Handle(new DeleteAssetRequest(id), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Asset.NotFound");
        await _context.DidNotReceive().SaveChangesAsync(Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Handle_WhenAssetExists_RemovesAndSaves()
    {
        var asset = new Asset { Id = Guid.NewGuid(), Ticker = "AAPL", Name = "Apple Inc.", AssetType = AssetType.Stock };
        _context.Assets.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Asset?>(asset));
        _context.SaveChangesAsync(Arg.Any<CancellationToken>())
            .Returns(Task.FromResult(1));

        var result = await _handler.Handle(new DeleteAssetRequest(asset.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        _context.Assets.Received(1).Remove(asset);
        await _context.Received(1).SaveChangesAsync(Arg.Any<CancellationToken>());
    }
}
