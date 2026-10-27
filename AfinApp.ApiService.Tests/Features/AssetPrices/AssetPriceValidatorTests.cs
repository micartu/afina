using AfinApp.ApiService.Features.AssetPrices;
using AfinApp.ApiService.Features.AssetPrices.Requests;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.AssetPrices;

public class AssetPriceValidatorTests
{
    private readonly AssetPriceValidator _validator = new();

    [Theory]
    [InlineData(0)]
    [InlineData(-10.5)]
    public void Validate_WhenPriceIsZeroOrNegative_ShouldFail(decimal price)
    {
        var request = new CreateAssetPriceRequest(
            Guid.NewGuid(),
            DateTime.UtcNow,
            price
        );

        var result = _validator.Validate(request);

        result.IsValid.ShouldBeFalse();
        result.Errors.ShouldNotBeEmpty();
    }

    [Fact]
    public void Validate_WhenPriceIsValid_ShouldPass()
    {
        var request = new CreateAssetPriceRequest(
            Guid.NewGuid(),
            DateTime.UtcNow,
            150.25m
        );

        var result = _validator.Validate(request);

        result.IsValid.ShouldBeTrue();
        result.Errors.ShouldBeEmpty();
    }
}