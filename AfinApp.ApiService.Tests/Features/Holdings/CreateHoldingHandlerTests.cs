using AfinApp.ApiService.Features.Holdings;
using AfinApp.ApiService.Features.Holdings.Requests;
using AfinApp.Data.Context;
using FluentValidation;
using FluentValidation.Results;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Holdings;

public class CreateHoldingHandlerTests
{
    private readonly IHoldingRelevantContext _context = Substitute.For<IHoldingRelevantContext>();
    private readonly IValidator<IHoldingRequest> _validator = Substitute.For<IValidator<IHoldingRequest>>();
    private readonly CreateHoldingHandler _handler;

    public CreateHoldingHandlerTests()
    {
        _handler = new CreateHoldingHandler(_context, _validator);
    }

    [Fact]
    public async Task Handle_WhenValidationFails_ReturnsFailureWithoutSaving()
    {
        var request = new CreateHoldingRequest(Guid.NewGuid(), Guid.NewGuid(), 0m, 100m);

        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult([new ValidationFailure("Quantity", "Quantity must be greater than zero")]));

        var result = await _handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Validation.Failed");
        await _context.DidNotReceive().SaveChangesAsync(Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Handle_WhenValid_CreatesHoldingRecord()
    {
        var accountId = Guid.NewGuid();
        var assetId = Guid.NewGuid();
        var request = new CreateHoldingRequest(accountId, assetId, 5.25m, 100m);

        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());
        _context.SaveChangesAsync(Arg.Any<CancellationToken>())
            .Returns(Task.FromResult(1));

        var result = await _handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.AccountId.ShouldBe(accountId);
        result.Value.AssetId.ShouldBe(assetId);
        result.Value.Quantity.ShouldBe(5.25m);
        await _context.Received(1).SaveChangesAsync(Arg.Any<CancellationToken>());
    }
}