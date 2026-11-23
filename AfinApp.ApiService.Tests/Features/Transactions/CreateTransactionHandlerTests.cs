using AfinApp.ApiService.Features.Transactions;
using AfinApp.ApiService.Features.Transactions.Requests;
using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Entities;
using FluentValidation;
using FluentValidation.Results;
using Microsoft.EntityFrameworkCore;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Transactions;

public class CreateTransactionHandlerTests
{
    private readonly IOwnerAccessor _owner = OwnerAccessorStub.SignedIn();
    private readonly IValidator<ITransactionRequest> _validator = Substitute.For<IValidator<ITransactionRequest>>();
    private readonly ITransactionActorGuard _actors = Substitute.For<ITransactionActorGuard>();

    [Fact]
    public async Task Handle_WhenValidationFails_ReturnsFailureWithoutSaving()
    {
        using var context = TestContext.Create();
        var handler = new CreateTransactionHandler(context, _validator, _actors, _owner);
        var request = new CreateTransactionRequest(
            Guid.NewGuid(), Guid.NewGuid(), null, 0m, DateTime.UtcNow, "Groceries", TransactionType.Expense, null);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult([new ValidationFailure("Amount", "Amount must be greater than zero")]));

        var result = await handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Validation.Failed");
        (await context.Transactions.CountAsync()).ShouldBe(0);
    }

    [Fact]
    public async Task Handle_WhenValid_CreatesTransactionForTheCaller()
    {
        using var context = TestContext.Create();
        _validator.ValidateAsync(Arg.Any<ITransactionRequest>(), Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());

        var handler = new CreateTransactionHandler(context, _validator, _actors, _owner);
        var request = new CreateTransactionRequest(
            Guid.NewGuid(), Guid.NewGuid(), null, 50.00m, DateTime.UtcNow,
            "Supermarket shopping", TransactionType.Expense, null);

        var result = await handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.AccountId.ShouldBe(request.AccountId);
        result.Value.CategoryId.ShouldBe(request.CategoryId);
        result.Value.Amount.ShouldBe(50.00m);
        result.Value.Date.ShouldBe(request.Date);
        result.Value.Description.ShouldBe("Supermarket shopping");
        result.Value.Type.ShouldBe(TransactionType.Expense);
        result.Value.TargetAccountId.ShouldBeNull();
        // the row is stamped with the caller so nobody else can read it
        result.Value.OwnerId.ShouldBe(OwnerAccessorStub.DefaultOwner);
        (await context.Transactions.CountAsync()).ShouldBe(1);
    }

    [Fact]
    public async Task Handle_WhenTheActorIsNotTheCallersMember_ReturnsFailureWithoutSaving()
    {
        using var context = TestContext.Create();
        _validator.ValidateAsync(Arg.Any<ITransactionRequest>(), Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());
        _actors.FindViolationAsync(Arg.Any<ITransactionRequest>(), Arg.Any<CancellationToken>())
            .Returns(new AfinApp.Data.Shared.Error(
                AfinApp.Data.Shared.ErrorType.Validation, "Validation.Failed", "not your member"));

        var handler = new CreateTransactionHandler(context, _validator, _actors, _owner);
        var request = new CreateTransactionRequest(
            Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), 5m, DateTime.UtcNow, "Coffee", TransactionType.Expense, null);

        var result = await handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error!.Code.ShouldBe("Validation.Failed");
        (await context.Transactions.CountAsync()).ShouldBe(0);
    }
}
