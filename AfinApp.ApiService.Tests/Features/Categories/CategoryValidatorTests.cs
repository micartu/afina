using AfinApp.ApiService.Features.Categories;
using AfinApp.ApiService.Features.Categories.Requests;
using AfinApp.Data.Entities;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Categories;

public class CategoryValidatorTests
{
    private readonly CategoryValidator _validator = new();

    [Theory]
    [InlineData("")]
    [InlineData(" ")]
    [InlineData(null)]
    public void Validate_WhenNameIsNullOrWhiteSpace_ShouldHaveValidationError(string? invalidName)
    {
        var request = new CreateCategoryRequest(invalidName!, TransactionType.Expense, "#FF0000");

        var result = _validator.Validate(request);

        result.IsValid.ShouldBeFalse();
        result.Errors.ShouldContain(e => e.PropertyName == nameof(request.Name));
    }

    [Theory]
    [InlineData("")]
    [InlineData(" ")]
    [InlineData(null)]
    public void Validate_WhenHexColorIsNullOrWhiteSpace_ShouldHaveValidationError(string? invalidHexColor)
    {
        var request = new CreateCategoryRequest("Groceries", TransactionType.Expense, invalidHexColor!);

        var result = _validator.Validate(request);

        result.IsValid.ShouldBeFalse();
        result.Errors.ShouldContain(e => e.PropertyName == nameof(request.HexColor));
    }

    [Fact]
    public void Validate_WhenRequestIsValid_ShouldNotHaveErrors()
    {
        var request = new CreateCategoryRequest("Groceries", TransactionType.Expense, "#FF0000");

        var result = _validator.Validate(request);

        result.IsValid.ShouldBeTrue();
        result.Errors.ShouldBeEmpty();
    }
}
