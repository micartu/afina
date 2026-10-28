using AfinApp.ApiService.Features.Accounts;
using AfinApp.ApiService.Features.Accounts.Requests;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using Microsoft.EntityFrameworkCore;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Accounts;

public class GetAllAccountsHandlerTests
{
    private readonly IAccountRelevantContext _context = Substitute.For<IAccountRelevantContext>();
    private readonly DbSet<Account> _accounts = Substitute.For<DbSet<Account>, IAsyncEnumerable<Account>>();
    private readonly GetAllAccountsHandler _handler;

    public GetAllAccountsHandlerTests()
    {
        _context.Accounts.Returns(_accounts);
        _handler = new GetAllAccountsHandler(_context);
    }

    [Fact]
    public async Task Handle_WhenAccountsExist_ReturnsAllAccountsMapped()
    {
        var checking = new Account
        {
            Id = Guid.NewGuid(),
            FamilyId = Guid.NewGuid(),
            Name = "Checking Account",
            Type = AccountType.Checking,
            Currency = "USD",
            InitialBalance = 100m
        };
        var savings = new Account
        {
            Id = Guid.NewGuid(),
            FamilyId = Guid.NewGuid(),
            Name = "Savings Account",
            Type = AccountType.Savings,
            Currency = "EUR",
            InitialBalance = 250m
        };
        ((IAsyncEnumerable<Account>)_accounts).GetAsyncEnumerator(Arg.Any<CancellationToken>())
            .Returns(new AsyncEnumeratorStub<Account>(new[] { checking, savings }));

        var result = await _handler.Handle(new GetAllAccountsRequest(), CancellationToken.None);

        var responses = result.ToList();
        responses.Count.ShouldBe(2);

        var checkingResponse = responses.Single(x => x.Name == "Checking Account");
        checkingResponse.Id.ShouldBe(checking.Id);
        checkingResponse.FamilyId.ShouldBe(checking.FamilyId);
        checkingResponse.Type.ShouldBe(AccountType.Checking);
        checkingResponse.Currency.ShouldBe("USD");
        checkingResponse.InitialBalance.ShouldBe(100m);

        var savingsResponse = responses.Single(x => x.Name == "Savings Account");
        savingsResponse.Id.ShouldBe(savings.Id);
        savingsResponse.Currency.ShouldBe("EUR");
    }

    [Fact]
    public async Task Handle_WhenNoAccountsExist_ReturnsEmptyCollection()
    {
        ((IAsyncEnumerable<Account>)_accounts).GetAsyncEnumerator(Arg.Any<CancellationToken>())
            .Returns(new AsyncEnumeratorStub<Account>(Array.Empty<Account>()));

        var result = await _handler.Handle(new GetAllAccountsRequest(), CancellationToken.None);

        result.ShouldBeEmpty();
    }
}
