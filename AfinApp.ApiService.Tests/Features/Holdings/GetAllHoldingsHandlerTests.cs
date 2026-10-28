using AfinApp.ApiService.Features.Holdings;
using AfinApp.ApiService.Features.Holdings.Requests;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using Microsoft.EntityFrameworkCore;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Holdings;

public class GetAllHoldingsHandlerTests
{
    private readonly IHoldingRelevantContext _context = Substitute.For<IHoldingRelevantContext>();
    private readonly DbSet<Holding> _holdings = Substitute.For<DbSet<Holding>, IAsyncEnumerable<Holding>>();
    private readonly GetAllHoldingsHandler _handler;

    public GetAllHoldingsHandlerTests()
    {
        _context.Holdings.Returns(_holdings);
        _handler = new GetAllHoldingsHandler(_context);
    }

    [Fact]
    public async Task Handle_WhenHoldingsExist_ReturnsAllHoldingsMapped()
    {
        var appleHolding = new Holding
        {
            Id = Guid.NewGuid(),
            AccountId = Guid.NewGuid(),
            AssetId = Guid.NewGuid(),
            Quantity = 5.25m,
            AverageCostBasis = 100m
        };
        var bitcoinHolding = new Holding
        {
            Id = Guid.NewGuid(),
            AccountId = Guid.NewGuid(),
            AssetId = Guid.NewGuid(),
            Quantity = 0.5m,
            AverageCostBasis = 35000m
        };
        ((IAsyncEnumerable<Holding>)_holdings).GetAsyncEnumerator(Arg.Any<CancellationToken>())
            .Returns(new AsyncEnumeratorStub<Holding>(new[] { appleHolding, bitcoinHolding }));

        var result = await _handler.Handle(new GetAllHoldingsRequest(), CancellationToken.None);

        var responses = result.ToList();
        responses.Count.ShouldBe(2);
        responses.Single(x => x.Quantity == 5.25m).Id.ShouldBe(appleHolding.Id);
        responses.Single(x => x.Quantity == 0.5m).AverageCostBasis.ShouldBe(35000m);
    }

    [Fact]
    public async Task Handle_WhenNoHoldingsExist_ReturnsEmptyCollection()
    {
        ((IAsyncEnumerable<Holding>)_holdings).GetAsyncEnumerator(Arg.Any<CancellationToken>())
            .Returns(new AsyncEnumeratorStub<Holding>(Array.Empty<Holding>()));

        var result = await _handler.Handle(new GetAllHoldingsRequest(), CancellationToken.None);

        result.ShouldBeEmpty();
    }
}
