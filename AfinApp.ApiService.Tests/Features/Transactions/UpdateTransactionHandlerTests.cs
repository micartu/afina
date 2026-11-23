using AfinApp.ApiService.Features.Transactions;
using AfinApp.ApiService.Features.Transactions.Requests;
using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Entities;
using AfinApp.Data.Shared;
using FluentValidation;
using FluentValidation.Results;
using Microsoft.EntityFrameworkCore;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Transactions;

public class UpdateTransactionHandlerTests
{
    private readonly IOwnerAccessor _owner = OwnerAccessorStub.SignedIn();
    private readonly IValidator<ITransactionRequest> _validator = Substitute.For<IValidator<ITransactionRequest>>();
    private readonly ITransactionActorGuard _actors = Substitute.For<ITransactionActorGuard>();

    [Fact]
    public async Task Handle_WhenValidationFails_ReturnsFailureWithoutSaving()
    {
        using var context = TestContext.Create();
        var handler = new UpdateTransactionHandler(context, _validator, _actors, _owner);
        var request = new UpdateTransactionRequest(
            Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), null, 0m, DateTime.UtcNow,
            "Groceries", TransactionType.Expense, null);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult([new ValidationFailure("Amount", "Amount must be greater than zero")]));

        var result = await handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Type.ShouldBe(ErrorType.Validation);
        result.Error.Code.ShouldBe("Validation.Failed");
        (await context.Transactions.CountAsync()).ShouldBe(0);
    }

    [Fact]
    public async Task Handle_WhenTransactionNotFound_ReturnsNotFoundError()
    {
        using var context = TestContext.Create();
        var handler = new UpdateTransactionHandler(context, _validator, _actors, _owner);
        var request = new UpdateTransactionRequest(
            Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), null, 50.00m, DateTime.UtcNow,
            "Groceries", TransactionType.Expense, null);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());

        var result = await handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Transaction.NotFound");
    }

    [Fact]
    public async Task Handle_WhenTransactionExists_UpdatesPropertiesAndSaves()
    {
        using var context = TestContext.Create();
        var date = DateTime.UtcNow;
        var transferTargetId = Guid.NewGuid();
        var transaction = new Transaction
        {
            Id = Guid.NewGuid(),
            OwnerId = OwnerAccessorStub.DefaultOwner,
            AccountId = Guid.NewGuid(),
            CategoryId = Guid.NewGuid(),
            Amount = 1m,
            Date = DateTime.UtcNow,
            Description = "Old description",
            Type = TransactionType.Income,
            TargetAccountId = null
        };
        context.Transactions.Add(transaction);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new UpdateTransactionHandler(context, _validator, _actors, _owner);
        var request = new UpdateTransactionRequest(
            transaction.Id, Guid.NewGuid(), Guid.NewGuid(), null, 75.50m, date,
            "Transfer to savings", TransactionType.Expense, transferTargetId);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());

        var result = await handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.Id.ShouldBe(transaction.Id);
        result.Value.AccountId.ShouldBe(request.AccountId);
        result.Value.CategoryId.ShouldBe(request.CategoryId);
        result.Value.Amount.ShouldBe(75.50m);
        result.Value.Date.ShouldBe(date);
        result.Value.Description.ShouldBe("Transfer to savings");
        result.Value.Type.ShouldBe(TransactionType.Expense);
        result.Value.TargetAccountId.ShouldBe(transferTargetId);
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
            Amount = 1m,
            Date = DateTime.UtcNow,
            Description = "Theirs",
            Type = TransactionType.Income
        };
        context.Transactions.Add(transaction);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new UpdateTransactionHandler(context, _validator, _actors, _owner);
        var request = new UpdateTransactionRequest(
            transaction.Id, Guid.NewGuid(), null, null, 999m, DateTime.UtcNow,
            "Hijacked", TransactionType.Expense, null);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());

        var result = await handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error!.Code.ShouldBe("Transaction.NotFound");
        context.ChangeTracker.Clear();
        (await context.Transactions.SingleAsync(t => t.Id == transaction.Id)).Description.ShouldBe("Theirs");
    }
}
