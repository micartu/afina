using AfinApp.ApiService.Features.AssetPrices;
using AfinApp.ApiService.Features.AssetPrices.Requests;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using AfinApp.Data.Shared;
using FluentValidation;
using FluentValidation.Results;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.AssetPrices;

public class UpdateAssetPriceHandlerTests
{
    private readonly IAssetPriceRelevantContext _context = Substitute.For<IAssetPriceRelevantContext>();
    private readonly IValidator<IAssetPriceRequest> _validator = Substitute.For<IValidator<IAssetPriceRequest>>();
    private readonly UpdateAssetPriceHandler _handler;

    public UpdateAssetPriceHandlerTests()
    {
        _handler = new UpdateAssetPriceHandler(_context, _validator);
    }

    [Fact]
    public async Task Handle_WhenValidationFails_ReturnsFailureWithoutSaving()
    {
        var request = new UpdateAssetPriceRequest(Guid.NewGuid(), Guid.NewGuid(), DateTime.UtcNow, 0m);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult([new ValidationFailure("ClosePrice", "Close price must be greater than zero")]));

        var result = await _handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Type.ShouldBe(ErrorType.Validation);
        result.Error.Code.ShouldBe("Validation.Failed");
        await _context.DidNotReceive().SaveChangesAsync(Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Handle_WhenAssetPriceNotFound_ReturnsNotFoundError()
    {
        var request = new UpdateAssetPriceRequest(Guid.NewGuid(), Guid.NewGuid(), DateTime.UtcNow, 3500.50m);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());
        _context.AssetPrices.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<AssetPrice?>((AssetPrice?)null));

        var result = await _handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("AssetPrice.NotFound");
        await _context.DidNotReceive().SaveChangesAsync(Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Handle_WhenAssetPriceExists_UpdatesPropertiesAndSaves()
    {
        var date = DateTime.UtcNow;
        var assetPrice = new AssetPrice { Id = Guid.NewGuid(), AssetId = Guid.NewGuid(), Date = DateTime.UtcNow, ClosePrice = 1m };
        var request = new UpdateAssetPriceRequest(assetPrice.Id, Guid.NewGuid(), date, 3500.50m);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());
        _context.AssetPrices.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<AssetPrice?>(assetPrice));
        _context.SaveChangesAsync(Arg.Any<CancellationToken>())
            .Returns(Task.FromResult(1));

        var result = await _handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.Id.ShouldBe(assetPrice.Id);
        result.Value.AssetId.ShouldBe(request.AssetId);
        result.Value.Date.ShouldBe(date);
        result.Value.ClosePrice.ShouldBe(3500.50m);
        await _context.Received(1).SaveChangesAsync(Arg.Any<CancellationToken>());
    }
}
