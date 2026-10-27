using AfinApp.ApiService.Features.Assets;
using AfinApp.ApiService.Features.Assets.Requests;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using FluentValidation;
using FluentValidation.Results;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Assets;

public class CreateAssetHandlerTests
{
    private readonly IAssetRelevantContext _context = Substitute.For<IAssetRelevantContext>();
    private readonly IValidator<IAssetRequest> _validator = Substitute.For<IValidator<IAssetRequest>>();
    private readonly CreateAssetHandler _handler;

    public CreateAssetHandlerTests()
    {
        _handler = new CreateAssetHandler(_context, _validator);
    }

    [Fact]
    public async Task Handle_WhenValidationPasses_CreatesAndPersistsAsset()
    {
        var request = new CreateAssetRequest("BTC", "Bitcoin", AssetType.Crypto);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());

        _context.SaveChangesAsync(Arg.Any<CancellationToken>()).Returns(Task.FromResult(1));

        var result = await _handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.Ticker.ShouldBe("BTC");
        result.Value.Name.ShouldBe("Bitcoin");
        await _context.Received(1).SaveChangesAsync(Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Handle_WhenValidationFails_ReturnsFailureWithoutDbCall()
    {
        var request = new CreateAssetRequest("", "Bitcoin", AssetType.Crypto);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult([new ValidationFailure("Ticker", "Ticker is required")]));

        var result = await _handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        await _context.DidNotReceive().SaveChangesAsync(Arg.Any<CancellationToken>());
    }
}