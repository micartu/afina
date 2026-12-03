using AfinApp.ApiService.Features.Data;
using AfinApp.ApiService.Features.Data.Requests;
using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using Microsoft.EntityFrameworkCore;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Data;

/// <summary>
/// "Delete everything I have" has to wipe the whole account of the caller and nothing else: the
/// household of another user of the same deployment must survive untouched.
/// </summary>
public class DeleteAllDataHandlerTests
{
    private static readonly Guid TheirAccount = Guid.NewGuid();

    private readonly IOwnerAccessor _owner = OwnerAccessorStub.SignedIn();

    [Fact]
    public async Task Handle_RemovesEveryRecordOfTheCaller()
    {
        using var context = TestContext.Create();
        await Seed(context);

        var result = await new DeleteAllDataHandler(context, _owner)
            .Handle(new DeleteAllDataRequest(), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.Transactions.ShouldBe(2);
        result.Value.Accounts.ShouldBe(1);
        result.Value.Categories.ShouldBe(1);
        result.Value.Members.ShouldBe(2);
        result.Value.Families.ShouldBe(1);
        // the holding hangs off the account, so it goes with it
        result.Value.Holdings.ShouldBe(1);

        const string me = OwnerAccessorStub.DefaultOwner;
        (await context.Transactions.CountAsync(t => t.OwnerId == me)).ShouldBe(0);
        (await context.Accounts.CountAsync(a => a.OwnerId == me)).ShouldBe(0);
        (await context.Categories.CountAsync(c => c.OwnerId == me)).ShouldBe(0);
        (await context.Users.CountAsync(u => u.OwnerId == me)).ShouldBe(0);
        (await context.Families.CountAsync(f => f.OwnerId == me)).ShouldBe(0);
        (await context.Holdings.CountAsync(h => h.AccountId != TheirAccount)).ShouldBe(0);
        // assets are shared reference data: nobody's private records
        (await context.Assets.CountAsync()).ShouldBe(1);
    }

    [Fact]
    public async Task Handle_LeavesTheRecordsOfOtherUsersAlone()
    {
        using var context = TestContext.Create();
        await Seed(context);

        await new DeleteAllDataHandler(context, _owner)
            .Handle(new DeleteAllDataRequest(), CancellationToken.None);

        (await context.Accounts.CountAsync(a => a.OwnerId == "somebody-else")).ShouldBe(1);
        (await context.Transactions.CountAsync(t => t.OwnerId == "somebody-else")).ShouldBe(1);
        (await context.Categories.CountAsync(c => c.OwnerId == "somebody-else")).ShouldBe(1);
        (await context.Users.CountAsync(u => u.OwnerId == "somebody-else")).ShouldBe(1);
        (await context.Families.CountAsync(f => f.OwnerId == "somebody-else")).ShouldBe(1);
        (await context.Holdings.CountAsync(h => h.AccountId == TheirAccount)).ShouldBe(1);
    }

    [Fact]
    public async Task Handle_WhenTheCallerHasNothing_StillSucceeds()
    {
        using var context = TestContext.Create();

        var result = await new DeleteAllDataHandler(context, _owner)
            .Handle(new DeleteAllDataRequest(), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value!.Transactions.ShouldBe(0);
    }

    [Fact]
    public async Task Handle_WithoutASignedInUser_Refuses()
    {
        using var context = TestContext.Create();
        await Seed(context);

        var result = await new DeleteAllDataHandler(context, OwnerAccessorStub.Anonymous())
            .Handle(new DeleteAllDataRequest(), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error!.Type.ShouldBe(AfinApp.Data.Shared.ErrorType.Unauthorized);
        // an anonymous caller must never be read as "all data"
        (await context.Transactions.CountAsync()).ShouldBe(3);
    }

    /// <summary>One household of the caller, one of somebody else, one shared asset.</summary>
    private static async Task Seed(AfinAppContext context)
    {
        const string me = OwnerAccessorStub.DefaultOwner;
        const string them = "somebody-else";

        var myFamily = new Family { Id = Guid.NewGuid(), Name = "Mine", OwnerId = me };
        var theirFamily = new Family { Id = Guid.NewGuid(), Name = "Theirs", OwnerId = them };
        var myAccount = new Account
        {
            Id = Guid.NewGuid(),
            FamilyId = myFamily.Id,
            OwnerId = me,
            Name = "Checking",
            Type = AccountType.Checking,
            Currency = "USD"
        };
        var theirName = new Account
        {
            Id = TheirAccount,
            FamilyId = theirFamily.Id,
            OwnerId = them,
            Name = "Theirs",
            Type = AccountType.Checking,
            Currency = "USD"
        };
        var myCategory = new Category
        {
            Id = Guid.NewGuid(),
            OwnerId = me,
            Name = "Groceries",
            Type = TransactionType.Expense
        };
        var theirCategory = new Category
        {
            Id = Guid.NewGuid(),
            OwnerId = them,
            Name = "Rent",
            Type = TransactionType.Expense
        };
        var asset = new Asset
        {
            Id = Guid.NewGuid(),
            Ticker = "VOO",
            Name = "Vanguard S&P 500",
            AssetType = AssetType.ETF
        };

        context.Families.AddRange(myFamily, theirFamily);
        context.Accounts.AddRange(myAccount, theirName);
        context.Categories.AddRange(myCategory, theirCategory);
        context.Users.AddRange(
            // the signed-in caller and a member they added by hand
            new User
            {
                Id = Guid.NewGuid(),
                FamilyId = myFamily.Id,
                OwnerId = me,
                KeycloakSubject = me,
                Email = "me@example.com",
                DisplayName = "Me"
            },
            new User
            {
                Id = Guid.NewGuid(),
                FamilyId = myFamily.Id,
                OwnerId = me,
                Email = "kid@example.com",
                DisplayName = "Kid"
            },
            new User
            {
                Id = Guid.NewGuid(),
                FamilyId = theirFamily.Id,
                OwnerId = them,
                KeycloakSubject = them,
                Email = "them@example.com",
                DisplayName = "Them"
            });
        context.Assets.Add(asset);
        context.Holdings.AddRange(
            new Holding
            {
                Id = Guid.NewGuid(),
                AccountId = myAccount.Id,
                AssetId = asset.Id,
                Quantity = 1,
                AverageCostBasis = 100
            },
            new Holding
            {
                Id = Guid.NewGuid(),
                AccountId = theirName.Id,
                AssetId = asset.Id,
                Quantity = 2,
                AverageCostBasis = 200
            });
        context.Transactions.AddRange(
            Transaction(myAccount.Id, myCategory.Id, me, -10),
            Transaction(myAccount.Id, myCategory.Id, me, 5),
            Transaction(theirName.Id, theirCategory.Id, them, -20));

        await context.SaveChangesAsync(CancellationToken.None);
    }

    private static Transaction Transaction(Guid accountId, Guid categoryId, string ownerId, decimal amount) =>
        new()
        {
            Id = Guid.NewGuid(),
            AccountId = accountId,
            CategoryId = categoryId,
            OwnerId = ownerId,
            Amount = amount,
            Date = new DateTime(2026, 11, 17, 12, 0, 0, DateTimeKind.Utc),
            Description = "Test",
            Type = amount < 0 ? TransactionType.Expense : TransactionType.Income
        };
}
