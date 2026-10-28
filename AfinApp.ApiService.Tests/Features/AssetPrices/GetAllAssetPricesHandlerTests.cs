using AfinApp.ApiService.Features.AssetPrices;
using AfinApp.ApiService.Features.AssetPrices.Requests;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using Microsoft.EntityFrameworkCore;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.AssetPrices;

public class GetAllAssetPricesHandlerTests
{
    private readonly IAssetPriceRelevantContext _context = Substitute.For<IAssetPriceRelevantContext>();
    private readonly DbSet<AssetPrice> _assetPrices = Substitute.For<DbSet<AssetPrice>, IAsyncEnumerable<AssetPrice>>();
    private readonly GetAllAssetPricesHandler _handler;

    public GetAllAssetPricesHandlerTests()
    {
        _context.AssetPrices.Returns(_assetPrices);
        _handler = new GetAllAssetPricesHandler(_context);
    }

    [Fact]
    public async Task Handle_WhenAssetPricesExist_ReturnsAllAssetPricesMapped()
    {
        var first = new AssetPrice { Id = Guid.NewGuid(), AssetId = Guid.NewGuid(), Date = DateTime.UtcNow, ClosePrice = 3500.50m };
        var second = new AssetPrice { Id = Guid.NewGuid(), AssetId = Guid.NewGuid(), Date = DateTime.UtcNow, ClosePrice = 150.25m };
        ((IAsyncEnumerable<AssetPrice>)_assetPrices).GetAsyncEnumerator(Arg.Any<CancellationToken>())
            .Returns(new AsyncEnumeratorStub<AssetPrice>(new[] { first, second }));

        var result = await _handler.Handle(new GetAllAssetPricesRequest(), CancellationToken.None);

        var responses = result.ToList();
        responses.Count.ShouldBe(2);
        responses.Single(x => x.ClosePrice == 3500.50m).Id.ShouldBe(first.Id);
        responses.Single(x => x.ClosePrice == 150.25m).Id.ShouldBe(second.Id);
    }

    [Fact]
    public async Task Handle_WhenNoAssetPricesExist_ReturnsEmptyCollection()
    {
        ((IAsyncEnumerable<AssetPrice>)_assetPrices).GetAsyncEnumerator(Arg.Any<CancellationToken>())
            .Returns(new AsyncEnumeratorStub<AssetPrice>(Array.Empty<AssetPrice>()));

        var result = await _handler.Handle(new GetAllAssetPricesRequest(), CancellationToken.None);

        result.ShouldBeEmpty();
    }
}
