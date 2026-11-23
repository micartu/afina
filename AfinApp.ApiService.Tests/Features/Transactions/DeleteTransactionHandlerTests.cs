using AfinApp.ApiService.Features.Transactions;
using AfinApp.ApiService.Features.Transactions.Requests;
using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Entities;
using Microsoft.EntityFrameworkCore;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Transactions;

public class DeleteTransactionHandlerTests
{
    private readonly IOwnerAccessor _owner = OwnerAccessorStub.SignedIn();

    [Fact]
    public async Task Handle_WhenTransactionDoesNotExist_ReturnsNotFound()
    {
        using var context = TestContext.Create();
        var handler = new DeleteTransactionHandler(context, _owner);

        var result = await handler.Handle(new DeleteTransactionRequest(Guid.NewGuid()), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Transaction.NotFound");
    }

    [Fact]
    public async Task Handle_WhenTransactionExists_RemovesAndSaves()
    {
        using var context = TestContext.Create();
        var transaction = new Transaction
        {
            Id = Guid.NewGuid(),
            OwnerId = OwnerAccessorStub.DefaultOwner,
            AccountId = Guid.NewGuid(),
            Amount = 100,
            Date = DateTime.UtcNow,
            Type = TransactionType.Income
        };
        context.Transactions.Add(transaction);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new DeleteTransactionHandler(context, _owner);
        var result = await handler.Handle(new DeleteTransactionRequest(transaction.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        (await context.Transactions.CountAsync()).ShouldBe(0);
    }

    [Fact]
    public async Task Handle_WhenTheTransactionBelongsToSomebodyElse_LeavesItAlone()
    {
        using var context = TestContext.Create();
        var transaction = new Transaction
        {
            Id = Guid.NewGuid(),
            OwnerId = "somebody-else",
            AccountId = Guid.NewGuid(),
            Amount = 100,
            Date = DateTime.UtcNow,
            Type = TransactionType.Income
        };
        context.Transactions.Add(transaction);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new DeleteTransactionHandler(context, _owner);
        var result = await handler.Handle(new DeleteTransactionRequest(transaction.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error!.Code.ShouldBe("Transaction.NotFound");
        (await context.Transactions.CountAsync()).ShouldBe(1);
    }
}
