using AfinApp.ApiService.Features.Accounts;
using AfinApp.ApiService.Features.Accounts.Requests;
using AfinApp.Data.Entities;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Accounts;

public class AccountValidatorTests
{
    private readonly AccountValidator _validator = new();

    [Theory]
    [InlineData("")]
    [InlineData(" ")]
    [InlineData(null)]
    public void Validate_WhenNameIsNullOrWhiteSpace_ShouldHaveValidationError(string? invalidName)
    {
        var request = new CreateAccountRequest(
            Guid.NewGuid(),
            invalidName!,
            AccountType.Checking,
            "USD",
            0m
        );

        var result = _validator.Validate(request);

        result.IsValid.ShouldBeFalse();
        result.Errors.ShouldContain(e => e.PropertyName == nameof(request.Name));
    }

    [Theory]
    [InlineData("")]
    [InlineData("toolongcurrency")]
    public void Validate_WhenCurrencyIsInvalid_ShouldHaveValidationError(string invalidCurrency)
    {
        var request = new CreateAccountRequest(
            Guid.NewGuid(),
            "Main Account",
            AccountType.Checking,
            invalidCurrency,
            0m
        );

        var result = _validator.Validate(request);

        result.IsValid.ShouldBeFalse();
        result.Errors.ShouldContain(e => e.PropertyName == nameof(request.Currency));
    }

    [Fact]
    public void Validate_WhenRequestIsValid_ShouldNotHaveErrors()
    {
        var request = new CreateAccountRequest(
            Guid.NewGuid(),
            "Emergency Fund",
            AccountType.Savings,
            "EUR",
            500m
        );

        var result = _validator.Validate(request);

        result.IsValid.ShouldBeTrue();
        result.Errors.ShouldBeEmpty();
    }

    [Fact]
    public void Validate_WhenCreditCardHasALimit_ShouldNotHaveErrors()
    {
        var request = new CreateAccountRequest(
            Guid.NewGuid(),
            "Visa Gold",
            AccountType.CreditCard,
            "EUR",
            0m,
            CreditLimit: 5000m
        );

        var result = _validator.Validate(request);

        result.IsValid.ShouldBeTrue();
        result.Errors.ShouldBeEmpty();
    }

    [Fact]
    public void Validate_WhenCreditLimitIsNegative_ShouldHaveValidationError()
    {
        var request = new CreateAccountRequest(
            Guid.NewGuid(),
            "Visa Gold",
            AccountType.CreditCard,
            "EUR",
            0m,
            CreditLimit: -1m
        );

        var result = _validator.Validate(request);

        result.IsValid.ShouldBeFalse();
        result.Errors.ShouldContain(e => e.PropertyName == nameof(request.CreditLimit));
    }
}