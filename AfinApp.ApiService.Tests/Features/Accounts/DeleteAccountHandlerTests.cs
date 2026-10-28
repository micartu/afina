using AfinApp.ApiService.Features.Accounts;
using AfinApp.ApiService.Features.Accounts.Requests;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Accounts;

public class DeleteAccountHandlerTests
{
    private readonly IAccountRelevantContext _context = Substitute.For<IAccountRelevantContext>();
    private readonly DeleteAccountHandler _handler;

    public DeleteAccountHandlerTests()
    {
        _handler = new DeleteAccountHandler(_context);
    }

    [Fact]
    public async Task Handle_WhenAccountDoesNotExist_ReturnsNotFound()
    {
        var id = Guid.NewGuid();
        _context.Accounts.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Account?>((Account?)null));

        var result = await _handler.Handle(new DeleteAccountRequest(id), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Account.NotFound");
        await _context.DidNotReceive().SaveChangesAsync(Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Handle_WhenAccountExists_RemovesAndSaves()
    {
        var account = new Account
        {
            Id = Guid.NewGuid(),
            FamilyId = Guid.NewGuid(),
            Name = "Checking Account",
            Type = AccountType.Checking,
            Currency = "USD"
        };
        _context.Accounts.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Account?>(account));
        _context.SaveChangesAsync(Arg.Any<CancellationToken>())
            .Returns(Task.FromResult(1));

        var result = await _handler.Handle(new DeleteAccountRequest(account.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        _context.Accounts.Received(1).Remove(account);
        await _context.Received(1).SaveChangesAsync(Arg.Any<CancellationToken>());
    }
}
