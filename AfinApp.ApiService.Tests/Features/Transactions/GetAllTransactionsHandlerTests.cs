using AfinApp.ApiService.Features.Transactions;
using AfinApp.ApiService.Features.Transactions.Requests;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using Microsoft.EntityFrameworkCore;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Transactions;

public class GetAllTransactionsHandlerTests
{
    private readonly ITransactionRelevantContext _context = Substitute.For<ITransactionRelevantContext>();
    private readonly DbSet<Transaction> _transactions = Substitute.For<DbSet<Transaction>, IAsyncEnumerable<Transaction>>();
    private readonly GetAllTransactionsHandler _handler;

    public GetAllTransactionsHandlerTests()
    {
        _context.Transactions.Returns(_transactions);
        _handler = new GetAllTransactionsHandler(_context);
    }

    [Fact]
    public async Task Handle_WhenTransactionsExist_ReturnsAllTransactionsMapped()
    {
        var expense = new Transaction
        {
            Id = Guid.NewGuid(),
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
            AccountId = Guid.NewGuid(),
            CategoryId = null,
            Amount = 2000m,
            Date = DateTime.UtcNow,
            Description = "Salary",
            Type = TransactionType.Income,
            TargetAccountId = null
        };
        ((IAsyncEnumerable<Transaction>)_transactions).GetAsyncEnumerator(Arg.Any<CancellationToken>())
            .Returns(new AsyncEnumeratorStub<Transaction>(new[] { expense, income }));

        var result = await _handler.Handle(new GetAllTransactionsRequest(), CancellationToken.None);

        var responses = result.ToList();
        responses.Count.ShouldBe(2);

        var expenseResponse = responses.Single(x => x.Description == "Supermarket shopping");
        expenseResponse.Id.ShouldBe(expense.Id);
        expenseResponse.Amount.ShouldBe(50.00m);
        expenseResponse.Type.ShouldBe(TransactionType.Expense);

        var incomeResponse = responses.Single(x => x.Description == "Salary");
        incomeResponse.CategoryId.ShouldBeNull();
        incomeResponse.Type.ShouldBe(TransactionType.Income);
    }

    [Fact]
    public async Task Handle_WhenNoTransactionsExist_ReturnsEmptyCollection()
    {
        ((IAsyncEnumerable<Transaction>)_transactions).GetAsyncEnumerator(Arg.Any<CancellationToken>())
            .Returns(new AsyncEnumeratorStub<Transaction>(Array.Empty<Transaction>()));

        var result = await _handler.Handle(new GetAllTransactionsRequest(), CancellationToken.None);

        result.ShouldBeEmpty();
    }
}
