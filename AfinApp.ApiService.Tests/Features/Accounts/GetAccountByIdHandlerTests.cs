using AfinApp.ApiService.Features.Accounts;
using AfinApp.ApiService.Features.Accounts.Requests;
using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Entities;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Accounts;

public class GetAccountByIdHandlerTests
{
    private readonly IOwnerAccessor _owner = OwnerAccessorStub.SignedIn();

    [Fact]
    public async Task Handle_WhenAccountNotFound_ReturnsNotFoundError()
    {
        using var context = TestContext.Create();
        var handler = new GetAccountByIdHandler(context, _owner);

        var result = await handler.Handle(new GetAccountByIdRequest(Guid.NewGuid()), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Account.NotFound");
    }

    [Fact]
    public async Task Handle_WhenAccountExists_ReturnsAccountResponse()
    {
        using var context = TestContext.Create();
        var account = new Account
        {
            Id = Guid.NewGuid(),
            FamilyId = Guid.NewGuid(),
            OwnerId = OwnerAccessorStub.DefaultOwner,
            Name = "Crypto Wallet",
            Currency = "USD",
            Type = AccountType.Investment
        };
        context.Accounts.Add(account);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new GetAccountByIdHandler(context, _owner);
        var result = await handler.Handle(new GetAccountByIdRequest(account.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.Id.ShouldBe(account.Id);
        result.Value.Name.ShouldBe("Crypto Wallet");
    }

    [Fact]
    public async Task Handle_WhenTheAccountBelongsToSomebodyElse_ReportsNotFound()
    {
        using var context = TestContext.Create();
        var account = new Account
        {
            Id = Guid.NewGuid(),
            FamilyId = Guid.NewGuid(),
            OwnerId = "somebody-else",
            Name = "Their Wallet",
            Currency = "USD",
            Type = AccountType.Investment
        };
        context.Accounts.Add(account);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new GetAccountByIdHandler(context, _owner);
        var result = await handler.Handle(new GetAccountByIdRequest(account.Id), CancellationToken.None);

        // a foreign id must not be confirmed to exist
        result.IsSuccess.ShouldBeFalse();
        result.Error!.Code.ShouldBe("Account.NotFound");
    }
}
