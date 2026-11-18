using AfinApp.ApiService.Features.Transactions;
using AfinApp.ApiService.Features.Transactions.Requests;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using FluentValidation;
using FluentValidation.Results;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Transactions;

public class CreateTransactionHandlerTests
{
    private readonly ITransactionRelevantContext _context = Substitute.For<ITransactionRelevantContext>();
    private readonly IValidator<ITransactionRequest> _validator = Substitute.For<IValidator<ITransactionRequest>>();
    private readonly ITransactionActorGuard _actors = Substitute.For<ITransactionActorGuard>();
    private readonly CreateTransactionHandler _handler;

    public CreateTransactionHandlerTests()
    {
        _handler = new CreateTransactionHandler(_context, _validator, _actors);
    }

    [Fact]
    public async Task Handle_WhenValidationFails_ReturnsFailureWithoutSaving()
    {
        var request = new CreateTransactionRequest(
            Guid.NewGuid(),
            Guid.NewGuid(),
            null,
            0m,
            DateTime.UtcNow,
            "Groceries",
            TransactionType.Expense,
            null
        );
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult([new ValidationFailure("Amount", "Amount must be greater than zero")]));

        var result = await _handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Validation.Failed");
        await _context.DidNotReceive().SaveChangesAsync(Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Handle_WhenValid_CreatesTransactionRecord()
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
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());
        _context.SaveChangesAsync(Arg.Any<CancellationToken>())
            .Returns(Task.FromResult(1));

        var result = await _handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.AccountId.ShouldBe(request.AccountId);
        result.Value.CategoryId.ShouldBe(request.CategoryId);
        result.Value.Amount.ShouldBe(50.00m);
        result.Value.Date.ShouldBe(request.Date);
        result.Value.Description.ShouldBe("Supermarket shopping");
        result.Value.Type.ShouldBe(TransactionType.Expense);
        result.Value.TargetAccountId.ShouldBeNull();
        await _context.Received(1).SaveChangesAsync(Arg.Any<CancellationToken>());
    }
}