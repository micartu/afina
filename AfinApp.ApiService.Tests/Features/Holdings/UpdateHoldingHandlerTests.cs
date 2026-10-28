using AfinApp.ApiService.Features.Holdings;
using AfinApp.ApiService.Features.Holdings.Requests;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using AfinApp.Data.Shared;
using FluentValidation;
using FluentValidation.Results;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Holdings;

public class UpdateHoldingHandlerTests
{
    private readonly IHoldingRelevantContext _context = Substitute.For<IHoldingRelevantContext>();
    private readonly IValidator<IHoldingRequest> _validator = Substitute.For<IValidator<IHoldingRequest>>();
    private readonly UpdateHoldingHandler _handler;

    public UpdateHoldingHandlerTests()
    {
        _handler = new UpdateHoldingHandler(_context, _validator);
    }

    [Fact]
    public async Task Handle_WhenValidationFails_ReturnsFailureWithoutSaving()
    {
        var request = new UpdateHoldingRequest(Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), 0m, 100m);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult([new ValidationFailure("Quantity", "Quantity must be greater than zero")]));

        var result = await _handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Type.ShouldBe(ErrorType.Validation);
        result.Error.Code.ShouldBe("Validation.Failed");
        await _context.DidNotReceive().SaveChangesAsync(Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Handle_WhenHoldingNotFound_ReturnsNotFoundError()
    {
        var request = new UpdateHoldingRequest(Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), 5.25m, 100m);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());
        _context.Holdings.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Holding?>((Holding?)null));

        var result = await _handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Holding.NotFound");
        await _context.DidNotReceive().SaveChangesAsync(Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Handle_WhenHoldingExists_UpdatesPropertiesAndSaves()
    {
        var holding = new Holding
        {
            Id = Guid.NewGuid(),
            AccountId = Guid.NewGuid(),
            AssetId = Guid.NewGuid(),
            Quantity = 1m,
            AverageCostBasis = 10m
        };
        var request = new UpdateHoldingRequest(holding.Id, Guid.NewGuid(), Guid.NewGuid(), 5.25m, 100m);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());
        _context.Holdings.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Holding?>(holding));
        _context.SaveChangesAsync(Arg.Any<CancellationToken>())
            .Returns(Task.FromResult(1));

        var result = await _handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.Id.ShouldBe(holding.Id);
        result.Value.AccountId.ShouldBe(request.AccountId);
        result.Value.AssetId.ShouldBe(request.AssetId);
        result.Value.Quantity.ShouldBe(5.25m);
        result.Value.AverageCostBasis.ShouldBe(100m);
        await _context.Received(1).SaveChangesAsync(Arg.Any<CancellationToken>());
    }
}
