using AfinApp.ApiService.Features.Assets;
using AfinApp.ApiService.Features.Assets.Requests;
using AfinApp.Data.Entities;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Assets;

public class AssetValidatorTests
{
    private readonly AssetValidator _validator = new();

    [Theory]
    [InlineData("")]
    [InlineData(" ")]
    [InlineData(null)]
    public void Validate_WhenTickerIsMissing_ShouldFailValidation(string? ticker)
    {
        var request = new CreateAssetRequest(ticker!, "Apple Inc.", AssetType.Stock);

        var result = _validator.Validate(request);

        result.IsValid.ShouldBeFalse();
        result.Errors.ShouldContain(x => x.PropertyName == nameof(request.Ticker));
    }

    [Fact]
    public void Validate_WhenValid_ShouldPassValidation()
    {
        var request = new CreateAssetRequest("AAPL", "Apple Inc.", AssetType.Stock);

        var result = _validator.Validate(request);

        result.IsValid.ShouldBeTrue();
    }
}