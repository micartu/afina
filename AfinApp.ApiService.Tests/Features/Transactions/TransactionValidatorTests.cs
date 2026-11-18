using AfinApp.ApiService.Features.Transactions;
using AfinApp.ApiService.Features.Transactions.Requests;
using AfinApp.Data.Entities;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Transactions;

public class TransactionValidatorTests
{
    private readonly TransactionValidator _validator = new();

    // Expenses are stored with a negative amount (the import keeps the sign of the
    // CSV row), so the sign of Amount carries meaning rather than being an error.
    [Theory]
    [InlineData(0)]
    [InlineData(-100)]
    [InlineData(50)]
    public void Validate_WhenAmountHasAnySign_ShouldPass(decimal amount)
    {
        var request = new CreateTransactionRequest(
            Guid.NewGuid(),
            Guid.NewGuid(),
            null,
            amount,
            DateTime.UtcNow,
            "Groceries",
            TransactionType.Expense,
            null
        );

        var result = _validator.Validate(request);

        result.IsValid.ShouldBeTrue();
        result.Errors.ShouldNotContain(e => e.PropertyName == nameof(request.Amount));
    }

    [Fact]
    public void Validate_WhenDescriptionIsEmpty_ShouldFail()
    {
        var request = new CreateTransactionRequest(
            Guid.NewGuid(),
            Guid.NewGuid(),
            null,
            -100,
            DateTime.UtcNow,
            "",
            TransactionType.Expense,
            null
        );

        var result = _validator.Validate(request);

        result.IsValid.ShouldBeFalse();
        result.Errors.ShouldContain(e => e.PropertyName == nameof(request.Description));
    }

    [Fact]
    public void Validate_WhenAllFieldsValid_ShouldPass()
    {
        var request = new CreateTransactionRequest(
            Guid.NewGuid(),
            Guid.NewGuid(),
            null,
            50.00m,
            DateTime.UtcNow,
            "Supermarket shopping",
            TransactionType.Expense,
            null
        );

        var result = _validator.Validate(request);

        result.IsValid.ShouldBeTrue();
    }
}