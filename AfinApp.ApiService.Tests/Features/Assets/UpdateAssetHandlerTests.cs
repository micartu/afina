using AfinApp.ApiService.Features.Assets;
using AfinApp.ApiService.Features.Assets.Requests;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using AfinApp.Data.Shared;
using FluentValidation;
using FluentValidation.Results;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Assets;

public class UpdateAssetHandlerTests
{
    private readonly IAssetRelevantContext _context = Substitute.For<IAssetRelevantContext>();
    private readonly IValidator<IAssetRequest> _validator = Substitute.For<IValidator<IAssetRequest>>();
    private readonly UpdateAssetHandler _handler;

    public UpdateAssetHandlerTests()
    {
        _handler = new UpdateAssetHandler(_context, _validator);
    }

    [Fact]
    public async Task Handle_WhenValidationFails_ReturnsFailureWithoutSaving()
    {
        var request = new UpdateAssetRequest(Guid.NewGuid(), "", "Apple Inc.", AssetType.Stock);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult([new ValidationFailure("Ticker", "Ticker is required")]));

        var result = await _handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Type.ShouldBe(ErrorType.Validation);
        result.Error.Code.ShouldBe("Validation.Failed");
        await _context.DidNotReceive().SaveChangesAsync(Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Handle_WhenAssetNotFound_ReturnsNotFoundError()
    {
        var request = new UpdateAssetRequest(Guid.NewGuid(), "AAPL", "Apple Inc.", AssetType.Stock);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());
        _context.Assets.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Asset?>((Asset?)null));

        var result = await _handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Asset.NotFound");
        await _context.DidNotReceive().SaveChangesAsync(Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Handle_WhenAssetExists_UpdatesPropertiesAndSaves()
    {
        var asset = new Asset { Id = Guid.NewGuid(), Ticker = "OLD", Name = "Old Name", AssetType = AssetType.Stock };
        var request = new UpdateAssetRequest(asset.Id, "AAPL", "Apple Inc.", AssetType.Crypto);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());
        _context.Assets.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Asset?>(asset));
        _context.SaveChangesAsync(Arg.Any<CancellationToken>())
            .Returns(Task.FromResult(1));

        var result = await _handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.Id.ShouldBe(asset.Id);
        result.Value.Ticker.ShouldBe("AAPL");
        result.Value.Name.ShouldBe("Apple Inc.");
        result.Value.AssetType.ShouldBe(AssetType.Crypto);
        await _context.Received(1).SaveChangesAsync(Arg.Any<CancellationToken>());
    }
}
