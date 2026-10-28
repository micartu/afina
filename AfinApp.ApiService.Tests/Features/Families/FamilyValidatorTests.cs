using AfinApp.ApiService.Features.Families;
using AfinApp.ApiService.Features.Families.Requests;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Families;

public class FamilyValidatorTests
{
    private readonly FamilyValidator _validator = new();

    [Theory]
    [InlineData("")]
    [InlineData(" ")]
    [InlineData(null)]
    public void Validate_WhenNameIsNullOrWhiteSpace_ShouldHaveValidationError(string? invalidName)
    {
        var request = new CreateFamilyRequest(invalidName!);

        var result = _validator.Validate(request);

        result.IsValid.ShouldBeFalse();
        result.Errors.ShouldContain(e => e.PropertyName == nameof(request.Name));
    }

    [Fact]
    public void Validate_WhenRequestIsValid_ShouldNotHaveErrors()
    {
        var request = new CreateFamilyRequest("Smith Household");

        var result = _validator.Validate(request);

        result.IsValid.ShouldBeTrue();
        result.Errors.ShouldBeEmpty();
    }
}
