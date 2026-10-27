using AfinApp.ApiService.Features.Accounts;
using AfinApp.ApiService.Features.Accounts.Requests;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Accounts;

public class GetAccountByIdHandlerTests
{
    private readonly IAccountRelevantContext _context = Substitute.For<IAccountRelevantContext>();
    private readonly GetAccountByIdHandler _handler;

    public GetAccountByIdHandlerTests()
    {
        _handler = new GetAccountByIdHandler(_context);
    }

    [Fact]
    public async Task Handle_WhenAccountNotFound_ReturnsNotFoundError()
    {
        var id = Guid.NewGuid();
        _context.Accounts.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Account?>((Account?)null));

        var result = await _handler.Handle(new GetAccountByIdRequest(id), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Account.NotFound");
    }

    [Fact]
    public async Task Handle_WhenAccountExists_ReturnsAccountResponse()
    {
        var account = new Account
        {
            Id = Guid.NewGuid(),
            FamilyId = Guid.NewGuid(),
            Name = "Crypto Wallet",
            Currency = "USD",
            Type = AccountType.Investment
        };

        _context.Accounts.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Account?>(account));

        var result = await _handler.Handle(new GetAccountByIdRequest(account.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.Id.ShouldBe(account.Id);
        result.Value.Name.ShouldBe("Crypto Wallet");
    }
}