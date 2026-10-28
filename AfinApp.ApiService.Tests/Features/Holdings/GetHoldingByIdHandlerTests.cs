using AfinApp.ApiService.Features.Holdings;
using AfinApp.ApiService.Features.Holdings.Requests;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Holdings;

public class GetHoldingByIdHandlerTests
{
    private readonly IHoldingRelevantContext _context = Substitute.For<IHoldingRelevantContext>();
    private readonly GetHoldingByIdHandler _handler;

    public GetHoldingByIdHandlerTests()
    {
        _handler = new GetHoldingByIdHandler(_context);
    }

    [Fact]
    public async Task Handle_WhenHoldingNotFound_ReturnsNotFoundError()
    {
        var id = Guid.NewGuid();
        _context.Holdings.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Holding?>((Holding?)null));

        var result = await _handler.Handle(new GetHoldingByIdRequest(id), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Holding.NotFound");
    }

    [Fact]
    public async Task Handle_WhenHoldingExists_ReturnsHoldingResponse()
    {
        var holding = new Holding
        {
            Id = Guid.NewGuid(),
            AccountId = Guid.NewGuid(),
            AssetId = Guid.NewGuid(),
            Quantity = 5.25m,
            AverageCostBasis = 100m
        };

        _context.Holdings.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Holding?>(holding));

        var result = await _handler.Handle(new GetHoldingByIdRequest(holding.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.Id.ShouldBe(holding.Id);
        result.Value.AccountId.ShouldBe(holding.AccountId);
        result.Value.AssetId.ShouldBe(holding.AssetId);
        result.Value.Quantity.ShouldBe(5.25m);
        result.Value.AverageCostBasis.ShouldBe(100m);
    }
}
