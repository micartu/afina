using AfinApp.ApiService.Features.Holdings;
using AfinApp.ApiService.Features.Holdings.Requests;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Holdings;

public class DeleteHoldingHandlerTests
{
    private readonly IHoldingRelevantContext _context = Substitute.For<IHoldingRelevantContext>();
    private readonly DeleteHoldingHandler _handler;

    public DeleteHoldingHandlerTests()
    {
        _handler = new DeleteHoldingHandler(_context);
    }

    [Fact]
    public async Task Handle_WhenHoldingDoesNotExist_ReturnsNotFound()
    {
        var id = Guid.NewGuid();
        _context.Holdings.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Holding?>((Holding?)null));

        var result = await _handler.Handle(new DeleteHoldingRequest(id), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Holding.NotFound");
        await _context.DidNotReceive().SaveChangesAsync(Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Handle_WhenHoldingExists_RemovesAndSaves()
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
        _context.SaveChangesAsync(Arg.Any<CancellationToken>())
            .Returns(Task.FromResult(1));

        var result = await _handler.Handle(new DeleteHoldingRequest(holding.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        _context.Holdings.Received(1).Remove(holding);
        await _context.Received(1).SaveChangesAsync(Arg.Any<CancellationToken>());
    }
}
