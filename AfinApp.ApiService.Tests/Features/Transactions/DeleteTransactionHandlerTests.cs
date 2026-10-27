using AfinApp.ApiService.Features.Transactions;
using AfinApp.ApiService.Features.Transactions.Requests;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Transactions;

public class DeleteTransactionHandlerTests
{
    private readonly ITransactionRelevantContext _context = Substitute.For<ITransactionRelevantContext>();
    private readonly DeleteTransactionHandler _handler;

    public DeleteTransactionHandlerTests()
    {
        _handler = new DeleteTransactionHandler(_context);
    }

    [Fact]
    public async Task Handle_WhenTransactionDoesNotExist_ReturnsNotFound()
    {
        var id = Guid.NewGuid();
        _context.Transactions.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Transaction?>((Transaction?)null));

        var result = await _handler.Handle(new DeleteTransactionRequest(id), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Transaction.NotFound");
        await _context.DidNotReceive().SaveChangesAsync(Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Handle_WhenTransactionExists_RemovesAndSaves()
    {
        var transaction = new Transaction
        {
            Id = Guid.NewGuid(),
            AccountId = Guid.NewGuid(),
            Amount = 100,
            Date = DateTime.UtcNow,
            Type = TransactionType.Income
        };

        _context.Transactions.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Transaction?>(transaction));
        _context.SaveChangesAsync(Arg.Any<CancellationToken>())
            .Returns(Task.FromResult(1));

        var result = await _handler.Handle(new DeleteTransactionRequest(transaction.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        _context.Transactions.Received(1).Remove(transaction);
        await _context.Received(1).SaveChangesAsync(Arg.Any<CancellationToken>());
    }
}