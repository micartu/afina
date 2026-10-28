using AfinApp.ApiService.Features.Transactions;
using AfinApp.ApiService.Features.Transactions.Requests;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Transactions;

public class GetTransactionByIdHandlerTests
{
    private readonly ITransactionRelevantContext _context = Substitute.For<ITransactionRelevantContext>();
    private readonly GetTransactionByIdHandler _handler;

    public GetTransactionByIdHandlerTests()
    {
        _handler = new GetTransactionByIdHandler(_context);
    }

    [Fact]
    public async Task Handle_WhenTransactionNotFound_ReturnsNotFoundError()
    {
        var id = Guid.NewGuid();
        _context.Transactions.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Transaction?>((Transaction?)null));

        var result = await _handler.Handle(new GetTransactionByIdRequest(id), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Transaction.NotFound");
    }

    [Fact]
    public async Task Handle_WhenTransactionExists_ReturnsTransactionResponse()
    {
        var date = DateTime.UtcNow;
        var categoryId = Guid.NewGuid();
        var transaction = new Transaction
        {
            Id = Guid.NewGuid(),
            AccountId = Guid.NewGuid(),
            CategoryId = categoryId,
            Amount = 50.00m,
            Date = date,
            Description = "Supermarket shopping",
            Type = TransactionType.Expense,
            TargetAccountId = null
        };

        _context.Transactions.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Transaction?>(transaction));

        var result = await _handler.Handle(new GetTransactionByIdRequest(transaction.Id), CancellationToken.None);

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
}
