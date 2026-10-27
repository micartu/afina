using AfinApp.ApiService.Features.Holdings;
using AfinApp.ApiService.Features.Holdings.Requests;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Holdings;

public class HoldingValidatorTests
{
    private readonly HoldingValidator _validator = new();

    [Theory]
    [InlineData(0)]
    [InlineData(-5)]
    public void Validate_WhenQuantityIsZeroOrNegative_ShouldFail(decimal quantity)
    {
        var request = new CreateHoldingRequest(
            Guid.NewGuid(),
            Guid.NewGuid(),
            quantity,
            100m
        );

        var result = _validator.Validate(request);

        result.IsValid.ShouldBeFalse();
        result.Errors.ShouldNotBeEmpty();
    }

    [Fact]
    public void Validate_WhenValid_ShouldPass()
    {
        var request = new CreateHoldingRequest(
            Guid.NewGuid(),
            Guid.NewGuid(),
            10.5m,
            150.00m
        );

        var result = _validator.Validate(request);

        result.IsValid.ShouldBeTrue();
        result.Errors.ShouldBeEmpty();
    }
}