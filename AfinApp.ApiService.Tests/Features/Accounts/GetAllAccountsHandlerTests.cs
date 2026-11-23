using AfinApp.ApiService.Features.Accounts;
using AfinApp.ApiService.Features.Accounts.Requests;
using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Entities;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Accounts;

public class GetAllAccountsHandlerTests
{
    private readonly IOwnerAccessor _owner = OwnerAccessorStub.SignedIn();

    [Fact]
    public async Task Handle_ReturnsOnlyTheCallersAccounts()
    {
        using var context = TestContext.Create();
        var checking = new Account
        {
            Id = Guid.NewGuid(),
            FamilyId = Guid.NewGuid(),
            OwnerId = OwnerAccessorStub.DefaultOwner,
            Name = "Checking Account",
            Type = AccountType.Checking,
            Currency = "USD",
            InitialBalance = 100m
        };
        var somebodyElses = new Account
        {
            Id = Guid.NewGuid(),
            FamilyId = Guid.NewGuid(),
            OwnerId = "somebody-else",
            Name = "Their Account",
            Type = AccountType.Savings,
            Currency = "EUR",
            InitialBalance = 250m
        };
        context.Accounts.AddRange(checking, somebodyElses);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new GetAllAccountsHandler(context, _owner);
        var result = await handler.Handle(new GetAllAccountsRequest(), CancellationToken.None);

        var responses = result.ToList();
        responses.Count.ShouldBe(1);
        responses[0].Id.ShouldBe(checking.Id);
        responses[0].Name.ShouldBe("Checking Account");
        responses[0].OwnerId.ShouldBe(OwnerAccessorStub.DefaultOwner);
    }

    [Fact]
    public async Task Handle_WhenTheCallerIsAnonymous_ReturnsNothing()
    {
        using var context = TestContext.Create();
        context.Accounts.Add(new Account
        {
            Id = Guid.NewGuid(),
            FamilyId = Guid.NewGuid(),
            OwnerId = OwnerAccessorStub.DefaultOwner,
            Name = "Checking Account",
            Type = AccountType.Checking,
            Currency = "USD"
        });
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new GetAllAccountsHandler(context, OwnerAccessorStub.Anonymous());
        var result = await handler.Handle(new GetAllAccountsRequest(), CancellationToken.None);

        result.ShouldBeEmpty();
    }
}
