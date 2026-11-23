using AfinApp.ApiService.Features.Transactions;
using AfinApp.ApiService.Features.Transactions.Requests;
using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Entities;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Transactions;

public class GetTransactionByIdHandlerTests
{
    private readonly IOwnerAccessor _owner = OwnerAccessorStub.SignedIn();

    [Fact]
    public async Task Handle_WhenTransactionNotFound_ReturnsNotFoundError()
    {
        using var context = TestContext.Create();
        var handler = new GetTransactionByIdHandler(context, _owner);

        var result = await handler.Handle(new GetTransactionByIdRequest(Guid.NewGuid()), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Transaction.NotFound");
    }

    [Fact]
    public async Task Handle_WhenTransactionExists_ReturnsTransactionResponse()
    {
        using var context = TestContext.Create();
        var date = DateTime.UtcNow;
        var categoryId = Guid.NewGuid();
        var transaction = new Transaction
        {
            Id = Guid.NewGuid(),
            OwnerId = OwnerAccessorStub.DefaultOwner,
            AccountId = Guid.NewGuid(),
            CategoryId = categoryId,
            Amount = 50.00m,
            Date = date,
            Description = "Supermarket shopping",
            Type = TransactionType.Expense,
            TargetAccountId = null
        };
        context.Transactions.Add(transaction);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new GetTransactionByIdHandler(context, _owner);
        var result = await handler.Handle(new GetTransactionByIdRequest(transaction.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.Id.ShouldBe(transaction.Id);
        result.Value.AccountId.ShouldBe(transaction.AccountId);
        result.Value.CategoryId.ShouldBe(categoryId);
        result.Value.Amount.ShouldBe(50.00m);
        result.Value.Date.ShouldBe(date);
        result.Value.Description.ShouldBe("Supermarket shopping");
        result.Value.Type.ShouldBe(TransactionType.Expense);
    }

    [Fact]
    public async Task Handle_WhenTheTransactionBelongsToSomebodyElse_ReportsNotFound()
    {
        using var context = TestContext.Create();
        var transaction = new Transaction
        {
            Id = Guid.NewGuid(),
            OwnerId = "somebody-else",
            AccountId = Guid.NewGuid(),
            Amount = 50.00m,
            Date = DateTime.UtcNow,
            Description = "Theirs",
            Type = TransactionType.Expense
        };
        context.Transactions.Add(transaction);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new GetTransactionByIdHandler(context, _owner);
        var result = await handler.Handle(new GetTransactionByIdRequest(transaction.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error!.Code.ShouldBe("Transaction.NotFound");
    }
}
