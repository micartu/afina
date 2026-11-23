using AfinApp.ApiService.Features.Transactions;
using AfinApp.ApiService.Features.Transactions.Requests;
using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Entities;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Transactions;

public class GetAllTransactionsHandlerTests
{
    private readonly IOwnerAccessor _owner = OwnerAccessorStub.SignedIn();

    [Fact]
    public async Task Handle_WhenTransactionsExist_ReturnsTheCallersTransactionsMapped()
    {
        using var context = TestContext.Create();
        var expense = new Transaction
        {
            Id = Guid.NewGuid(),
            OwnerId = OwnerAccessorStub.DefaultOwner,
            AccountId = Guid.NewGuid(),
            CategoryId = Guid.NewGuid(),
            Amount = 50.00m,
            Date = DateTime.UtcNow,
            Description = "Supermarket shopping",
            Type = TransactionType.Expense,
            TargetAccountId = null
        };
        var income = new Transaction
        {
            Id = Guid.NewGuid(),
            OwnerId = OwnerAccessorStub.DefaultOwner,
            AccountId = Guid.NewGuid(),
            CategoryId = null,
            Amount = 2000m,
            Date = DateTime.UtcNow,
            Description = "Salary",
            Type = TransactionType.Income,
            TargetAccountId = null
        };
        var somebodyElses = new Transaction
        {
            Id = Guid.NewGuid(),
            OwnerId = "somebody-else",
            AccountId = Guid.NewGuid(),
            Amount = 1m,
            Date = DateTime.UtcNow,
            Description = "Not mine",
            Type = TransactionType.Expense
        };
        context.Transactions.AddRange(expense, income, somebodyElses);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new GetAllTransactionsHandler(context, _owner);
        var result = await handler.Handle(new GetAllTransactionsRequest(), CancellationToken.None);

        var responses = result.ToList();
        responses.Count.ShouldBe(2);

        var expenseResponse = responses.Single(x => x.Description == "Supermarket shopping");
        expenseResponse.Id.ShouldBe(expense.Id);
        expenseResponse.Amount.ShouldBe(50.00m);
        expenseResponse.Type.ShouldBe(TransactionType.Expense);
        expenseResponse.OwnerId.ShouldBe(OwnerAccessorStub.DefaultOwner);

        var incomeResponse = responses.Single(x => x.Description == "Salary");
        incomeResponse.CategoryId.ShouldBeNull();
        incomeResponse.Type.ShouldBe(TransactionType.Income);
    }

    [Fact]
    public async Task Handle_WhenNoTransactionsExist_ReturnsEmptyCollection()
    {
        using var context = TestContext.Create();
        var handler = new GetAllTransactionsHandler(context, _owner);

        var result = await handler.Handle(new GetAllTransactionsRequest(), CancellationToken.None);

        result.ShouldBeEmpty();
    }

    [Fact]
    public async Task Handle_WhenTheCallerIsAnonymous_ReturnsNothing()
    {
        using var context = TestContext.Create();
        context.Transactions.Add(new Transaction
        {
            Id = Guid.NewGuid(),
            OwnerId = OwnerAccessorStub.DefaultOwner,
            AccountId = Guid.NewGuid(),
            Amount = 10m,
            Date = DateTime.UtcNow,
            Description = "Owned",
            Type = TransactionType.Expense
        });
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new GetAllTransactionsHandler(context, OwnerAccessorStub.Anonymous());
        var result = await handler.Handle(new GetAllTransactionsRequest(), CancellationToken.None);

        result.ShouldBeEmpty();
    }
}
