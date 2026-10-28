using AfinApp.ApiService.Features.Assets;
using AfinApp.ApiService.Features.Assets.Requests;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using Microsoft.EntityFrameworkCore;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Assets;

public class GetAllAssetsHandlerTests
{
    private readonly IAssetRelevantContext _context = Substitute.For<IAssetRelevantContext>();
    private readonly DbSet<Asset> _assets = Substitute.For<DbSet<Asset>, IAsyncEnumerable<Asset>>();
    private readonly GetAllAssetsHandler _handler;

    public GetAllAssetsHandlerTests()
    {
        _context.Assets.Returns(_assets);
        _handler = new GetAllAssetsHandler(_context);
    }

    [Fact]
    public async Task Handle_WhenAssetsExist_ReturnsAllAssetsMapped()
    {
        var apple = new Asset { Id = Guid.NewGuid(), Ticker = "AAPL", Name = "Apple Inc.", AssetType = AssetType.Stock };
        var bitcoin = new Asset { Id = Guid.NewGuid(), Ticker = "BTC", Name = "Bitcoin", AssetType = AssetType.Crypto };
        ((IAsyncEnumerable<Asset>)_assets).GetAsyncEnumerator(Arg.Any<CancellationToken>())
            .Returns(new AsyncEnumeratorStub<Asset>(new[] { apple, bitcoin }));

        var result = await _handler.Handle(new GetAllAssetsRequest(), CancellationToken.None);

        var responses = result.ToList();
        responses.Count.ShouldBe(2);

        var appleResponse = responses.Single(x => x.Ticker == "AAPL");
        appleResponse.Id.ShouldBe(apple.Id);
        appleResponse.Name.ShouldBe("Apple Inc.");
        appleResponse.AssetType.ShouldBe(AssetType.Stock);

        responses.Single(x => x.Ticker == "BTC").AssetType.ShouldBe(AssetType.Crypto);
    }

    [Fact]
    public async Task Handle_WhenNoAssetsExist_ReturnsEmptyCollection()
    {
        ((IAsyncEnumerable<Asset>)_assets).GetAsyncEnumerator(Arg.Any<CancellationToken>())
            .Returns(new AsyncEnumeratorStub<Asset>(Array.Empty<Asset>()));

        var result = await _handler.Handle(new GetAllAssetsRequest(), CancellationToken.None);

        result.ShouldBeEmpty();
    }
}
