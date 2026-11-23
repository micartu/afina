using AfinApp.ApiService.Features.Accounts;
using AfinApp.ApiService.Features.Accounts.Requests;
using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Entities;
using Microsoft.EntityFrameworkCore;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Accounts;

public class DeleteAccountHandlerTests
{
    private readonly IOwnerAccessor _owner = OwnerAccessorStub.SignedIn();

    [Fact]
    public async Task Handle_WhenAccountDoesNotExist_ReturnsNotFound()
    {
        using var context = TestContext.Create();
        var handler = new DeleteAccountHandler(context, _owner);

        var result = await handler.Handle(new DeleteAccountRequest(Guid.NewGuid()), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Account.NotFound");
    }

    [Fact]
    public async Task Handle_WhenAccountExists_RemovesAndSaves()
    {
        using var context = TestContext.Create();
        var account = new Account
        {
            Id = Guid.NewGuid(),
            FamilyId = Guid.NewGuid(),
            OwnerId = OwnerAccessorStub.DefaultOwner,
            Name = "Checking Account",
            Type = AccountType.Checking,
            Currency = "USD"
        };
        context.Accounts.Add(account);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new DeleteAccountHandler(context, _owner);
        var result = await handler.Handle(new DeleteAccountRequest(account.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        (await context.Accounts.CountAsync()).ShouldBe(0);
    }

    [Fact]
    public async Task Handle_WhenTheAccountBelongsToSomebodyElse_LeavesItAlone()
    {
        using var context = TestContext.Create();
        var account = new Account
        {
            Id = Guid.NewGuid(),
            FamilyId = Guid.NewGuid(),
            OwnerId = "somebody-else",
            Name = "Their Account",
            Type = AccountType.Checking,
            Currency = "USD"
        };
        context.Accounts.Add(account);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new DeleteAccountHandler(context, _owner);
        var result = await handler.Handle(new DeleteAccountRequest(account.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error!.Code.ShouldBe("Account.NotFound");
        (await context.Accounts.CountAsync()).ShouldBe(1);
    }
}
