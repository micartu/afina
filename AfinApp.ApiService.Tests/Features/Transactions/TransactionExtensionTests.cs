using AfinApp.ApiService.Features.Transactions;
using AfinApp.Data.Entities;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Transactions;

public class TransactionExtensionTests
{
    [Fact]
    public void ConvertToResponse_MapsEntityPropertiesCorrectly()
    {
        var date = DateTime.UtcNow;
        var categoryId = Guid.NewGuid();
        var targetAccountId = Guid.NewGuid();
        var transaction = new Transaction
        {
            Id = Guid.NewGuid(),
            AccountId = Guid.NewGuid(),
            CategoryId = categoryId,
            Amount = 75.50m,
            Date = date,
            Description = "Transfer to savings",
            Type = TransactionType.Expense,
            TargetAccountId = targetAccountId
        };

        var response = transaction.ConvertToResponse();

        response.ShouldNotBeNull();
        response.Id.ShouldBe(transaction.Id);
        response.AccountId.ShouldBe(transaction.AccountId);
        response.CategoryId.ShouldBe(categoryId);
        response.Amount.ShouldBe(75.50m);
        response.Date.ShouldBe(date);
        response.Description.ShouldBe("Transfer to savings");
        response.Type.ShouldBe(TransactionType.Expense);
        response.TargetAccountId.ShouldBe(targetAccountId);
    }

    [Fact]
    public void ConvertToResponse_WhenOptionalReferencesAreNull_MapsThemAsNull()
    {
        var transaction = new Transaction
        {
            Id = Guid.NewGuid(),
            AccountId = Guid.NewGuid(),
            CategoryId = null,
            Amount = 10m,
            Date = DateTime.UtcNow,
            Description = "Cash withdrawal",
            Type = TransactionType.Expense,
            TargetAccountId = null
        };

        var response = transaction.ConvertToResponse();

        response.CategoryId.ShouldBeNull();
        response.TargetAccountId.ShouldBeNull();
    }
}
