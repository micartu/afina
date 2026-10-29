using AfinApp.ApiService.Features.AssetPrices;
using AfinApp.ApiService.Features.AssetPrices.Requests;
using AfinApp.Data.Context;
using FluentValidation;
using FluentValidation.Results;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.AssetPrices;

public class CreateAssetPriceHandlerTests
{
    private readonly IAssetPriceRelevantContext _context = Substitute.For<IAssetPriceRelevantContext>();
    private readonly IValidator<IAssetPriceRequest> _validator = Substitute.For<IValidator<IAssetPriceRequest>>();
    private readonly CreateAssetPriceHandler _handler;

    public CreateAssetPriceHandlerTests()
    {
        _handler = new CreateAssetPriceHandler(_context, _validator);
    }

    [Fact]
    public async Task Handle_WhenValidationFails_ReturnsFailureWithoutSaving()
    {
        var request = new CreateAssetPriceRequest(Guid.NewGuid(), DateTime.UtcNow, 0m);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult([new ValidationFailure("ClosePrice", "Close price must be greater than zero")]));

        var result = await _handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Validation.Failed");
        await _context.DidNotReceive().SaveChangesAsync(Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Handle_WhenValid_InsertsPriceAndSaves()
    {
        var assetId = Guid.NewGuid();
        var date = DateTime.UtcNow;
        var request = new CreateAssetPriceRequest(assetId, date, 3500.50m);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());

        _context.SaveChangesAsync(Arg.Any<CancellationToken>()).Returns(Task.FromResult(1));

        var result = await _handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.AssetId.ShouldBe(assetId);
        result.Value.Date.ShouldBe(date);
        await _context.Received(1).SaveChangesAsync(Arg.Any<CancellationToken>());
    }
}