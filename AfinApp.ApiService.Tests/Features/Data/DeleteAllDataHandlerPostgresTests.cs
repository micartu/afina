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
/// "Delete everything I have" against a real PostgreSQL schema.
///
/// The in-memory provider has no foreign keys, so it happily accepts a deletion order PostgreSQL
/// rejects. Wiping an account with a transaction still filed under a category failed in
/// production with <c>23503 FK_Transactions_Categories_CategoryId</c>; this fixture keeps that
/// from coming back.
/// </summary>
public class DeleteAllDataHandlerPostgresTests : IAsyncLifetime
{
    private readonly PostgresTestContext _db = new();

    private AfinAppContext Context => _db.Context;

    public Task InitializeAsync() => _db.InitializeAsync();

    public Task DisposeAsync() => _db.DisposeAsync();

    [PostgresFact]
    public async Task Handle_RemovesACategoryATransactionStillPointsAt()
    {
        // the exact shape that failed: transaction -> category, both owned by the caller
        var (account, category, _) = await SeedCallerWithOneCategorizedTransaction();

        var result = await new DeleteAllDataHandler(Context, OwnerAccessorStub.SignedIn())
            .Handle(new DeleteAllDataRequest(), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue(result.Error?.Description);
        (await Context.Transactions.CountAsync()).ShouldBe(0);
        (await Context.Categories.CountAsync(c => c.Id == category)).ShouldBe(0);
        (await Context.Accounts.CountAsync(a => a.Id == account)).ShouldBe(0);
    }

    [PostgresFact]
    public async Task Handle_RemovesAMemberATransactionWasAttributedTo()
    {
        // ActorUserId has no cascade either, so the member has to go after the transactions
        var (_, _, member) = await SeedCallerWithOneCategorizedTransaction();

        var result = await new DeleteAllDataHandler(Context, OwnerAccessorStub.SignedIn())
            .Handle(new DeleteAllDataRequest(), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue(result.Error?.Description);
        (await Context.Users.CountAsync(u => u.Id == member)).ShouldBe(0);
    }

    [PostgresFact]
    public async Task Handle_RemovesATransferPointingAtAnotherAccount()
    {
        // TargetAccountId is a plain reference: the source row must be gone before the target
        var family = new Family { Id = Guid.NewGuid(), Name = "Mine", OwnerId = OwnerAccessorStub.DefaultOwner };
        var from = new Account
        {
            Id = Guid.NewGuid(), FamilyId = family.Id, OwnerId = OwnerAccessorStub.DefaultOwner,
            Name = "From", Type = AccountType.Checking, Currency = "USD"
        };
        var to = new Account
        {
            Id = Guid.NewGuid(), FamilyId = family.Id, OwnerId = OwnerAccessorStub.DefaultOwner,
            Name = "To", Type = AccountType.Savings, Currency = "USD"
        };
        Context.Families.Add(family);
        Context.Accounts.AddRange(from, to);
        Context.Transactions.Add(new Transaction
        {
            Id = Guid.NewGuid(),
            AccountId = from.Id,
            TargetAccountId = to.Id,
            OwnerId = OwnerAccessorStub.DefaultOwner,
            Amount = -50,
            Date = new DateTime(2026, 11, 17, 12, 0, 0, DateTimeKind.Utc),
            Description = "Move",
            Type = TransactionType.Transfer
        });
        await Context.SaveChangesAsync();

        var result = await new DeleteAllDataHandler(Context, OwnerAccessorStub.SignedIn())
            .Handle(new DeleteAllDataRequest(), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue(result.Error?.Description);
        (await Context.Accounts.CountAsync()).ShouldBe(0);
        (await Context.Families.CountAsync()).ShouldBe(0);
    }

    [PostgresFact]
    public async Task Handle_RemovesManyTransfersBetweenTheCallersOwnAccounts()
    {
        // the deployed account has thousands of transfers; TargetAccountId is a plain reference
        // with no cascade, so a batch that drops the target account first is rejected
        const string me = OwnerAccessorStub.DefaultOwner;
        var family = new Family { Id = Guid.NewGuid(), Name = "Mine", OwnerId = me };
        var from = new Account { Id = Guid.NewGuid(), FamilyId = family.Id, OwnerId = me, Name = "From", Type = AccountType.Checking, Currency = "USD" };
        var to = new Account { Id = Guid.NewGuid(), FamilyId = family.Id, OwnerId = me, Name = "To", Type = AccountType.Savings, Currency = "USD" };
        Context.Families.Add(family);
        Context.Accounts.AddRange(from, to);
        for (var i = 0; i < 500; i++)
        {
            Context.Transactions.Add(new Transaction
            {
                Id = Guid.NewGuid(),
                AccountId = i % 2 == 0 ? from.Id : to.Id,
                TargetAccountId = i % 2 == 0 ? to.Id : from.Id,
                OwnerId = me,
                Amount = -50,
                Date = new DateTime(2026, 11, 17, 12, 0, 0, DateTimeKind.Utc),
                Description = "Move",
                Type = TransactionType.Transfer
            });
        }
        await Context.SaveChangesAsync();

        var result = await new DeleteAllDataHandler(Context, OwnerAccessorStub.SignedIn())
            .Handle(new DeleteAllDataRequest(), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue(result.Error?.Description);
        (await Context.Transactions.CountAsync()).ShouldBe(0);
        (await Context.Accounts.CountAsync()).ShouldBe(0);
    }

    [PostgresFact]
    public async Task Handle_LeavesTheOtherHouseholdAndTheSharedAssetsAlone()
    {
        await SeedCallerWithOneCategorizedTransaction();
        var asset = new Asset { Id = Guid.NewGuid(), Ticker = "VOO", Name = "Vanguard S&P 500", AssetType = AssetType.ETF };
        var theirFamily = new Family { Id = Guid.NewGuid(), Name = "Theirs", OwnerId = "somebody-else" };
        var theirAccount = new Account
        {
            Id = Guid.NewGuid(), FamilyId = theirFamily.Id, OwnerId = "somebody-else",
            Name = "Theirs", Type = AccountType.Checking, Currency = "USD"
        };
        Context.Assets.Add(asset);
        Context.Families.Add(theirFamily);
        Context.Accounts.Add(theirAccount);
        Context.Holdings.Add(new Holding
        {
            Id = Guid.NewGuid(), AccountId = theirAccount.Id, AssetId = asset.Id,
            Quantity = 2, AverageCostBasis = 200
        });
        await Context.SaveChangesAsync();

        var result = await new DeleteAllDataHandler(Context, OwnerAccessorStub.SignedIn())
            .Handle(new DeleteAllDataRequest(), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue(result.Error?.Description);
        (await Context.Accounts.CountAsync(a => a.OwnerId == "somebody-else")).ShouldBe(1);
        (await Context.Families.CountAsync(f => f.OwnerId == "somebody-else")).ShouldBe(1);
        (await Context.Holdings.CountAsync(h => h.AccountId == theirAccount.Id)).ShouldBe(1);
        (await Context.Assets.CountAsync()).ShouldBe(1);
    }

    [PostgresFact]
    public async Task Handle_ReportsWhatItRemoved()
    {
        await SeedCallerWithOneCategorizedTransaction();
        var asset = new Asset { Id = Guid.NewGuid(), Ticker = "VOO", Name = "Vanguard S&P 500", AssetType = AssetType.ETF };
        var myAccount = await Context.Accounts.FirstAsync();
        Context.Assets.Add(asset);
        Context.Holdings.Add(new Holding
        {
            Id = Guid.NewGuid(), AccountId = myAccount.Id, AssetId = asset.Id,
            Quantity = 1, AverageCostBasis = 100
        });
        await Context.SaveChangesAsync();

        var result = await new DeleteAllDataHandler(Context, OwnerAccessorStub.SignedIn())
            .Handle(new DeleteAllDataRequest(), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue(result.Error?.Description);
        result.Value.ShouldNotBeNull();
        result.Value.Transactions.ShouldBe(1);
        result.Value.Accounts.ShouldBe(1);
        result.Value.Categories.ShouldBe(1);
        result.Value.Members.ShouldBe(1);
        result.Value.Families.ShouldBe(1);
        // the holding hangs off the account, so it goes with it
        result.Value.Holdings.ShouldBe(1);
    }

    [PostgresFact]
    public async Task Handle_WhenTheCallerHasNothing_StillSucceeds()
    {
        var result = await new DeleteAllDataHandler(Context, OwnerAccessorStub.SignedIn())
            .Handle(new DeleteAllDataRequest(), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue(result.Error?.Description);
        result.Value!.Transactions.ShouldBe(0);
        result.Value.Families.ShouldBe(0);
    }

    [PostgresFact]
    public async Task Handle_WithoutASignedInUser_RefusesAndKeepsEverything()
    {
        await SeedCallerWithOneCategorizedTransaction();

        var result = await new DeleteAllDataHandler(Context, OwnerAccessorStub.Anonymous())
            .Handle(new DeleteAllDataRequest(), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error!.Type.ShouldBe(AfinApp.Data.Shared.ErrorType.Unauthorized);
        // an anonymous caller must never be read as "all data"
        (await Context.Transactions.CountAsync()).ShouldBe(1);
        (await Context.Categories.CountAsync()).ShouldBe(1);
        (await Context.Accounts.CountAsync()).ShouldBe(1);
    }

    [PostgresFact]
    public async Task Handle_RemovesACategoryAnotherUsersTransactionIsFiledUnder()
    {
        // The row that broke the wipe in production: a transaction of another owner pointing at
        // the caller's category. Every read hides it (reads are filtered by OwnerId), but the
        // foreign key still blocks the delete with 23503.
        var (_, category, _) = await SeedCallerWithOneCategorizedTransaction();
        var theirFamily = new Family { Id = Guid.NewGuid(), Name = "Theirs", OwnerId = "somebody-else" };
        var theirAccount = new Account
        {
            Id = Guid.NewGuid(), FamilyId = theirFamily.Id, OwnerId = "somebody-else",
            Name = "Theirs", Type = AccountType.Checking, Currency = "USD"
        };
        var theirTransaction = new Transaction
        {
            Id = Guid.NewGuid(),
            AccountId = theirAccount.Id,
            CategoryId = category,
            OwnerId = "somebody-else",
            Amount = -5,
            Date = new DateTime(2026, 11, 17, 12, 0, 0, DateTimeKind.Utc),
            Description = "Theirs",
            Type = TransactionType.Expense
        };
        Context.Families.Add(theirFamily);
        Context.Accounts.Add(theirAccount);
        Context.Transactions.Add(theirTransaction);
        await Context.SaveChangesAsync();

        var result = await new DeleteAllDataHandler(Context, OwnerAccessorStub.SignedIn())
            .Handle(new DeleteAllDataRequest(), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue(result.Error?.Description);
        (await Context.Categories.CountAsync(c => c.Id == category)).ShouldBe(0);
        // their record survives, it only loses the pointer to a category which is gone.
        // (the bulk updates do not refresh the entities still tracked here, so the row is
        // read again from the database instead of trusting the earlier instance)
        Context.ChangeTracker.Clear();
        var kept = await Context.Transactions.SingleAsync(t => t.Id == theirTransaction.Id);
        kept.CategoryId.ShouldBeNull();
        (await Context.Accounts.CountAsync(a => a.Id == theirAccount.Id)).ShouldBe(1);
    }

    [PostgresFact]
    public async Task Handle_RemovesAMemberAnotherUsersTransactionWasAttributedTo()
    {
        var (_, _, member) = await SeedCallerWithOneCategorizedTransaction();
        var theirFamily = new Family { Id = Guid.NewGuid(), Name = "Theirs", OwnerId = "somebody-else" };
        var theirAccount = new Account
        {
            Id = Guid.NewGuid(), FamilyId = theirFamily.Id, OwnerId = "somebody-else",
            Name = "Theirs", Type = AccountType.Checking, Currency = "USD"
        };
        var theirTransaction = new Transaction
        {
            Id = Guid.NewGuid(),
            AccountId = theirAccount.Id,
            ActorUserId = member,
            OwnerId = "somebody-else",
            Amount = -5,
            Date = new DateTime(2026, 11, 17, 12, 0, 0, DateTimeKind.Utc),
            Description = "Theirs",
            Type = TransactionType.Expense
        };
        Context.Families.Add(theirFamily);
        Context.Accounts.Add(theirAccount);
        Context.Transactions.Add(theirTransaction);
        await Context.SaveChangesAsync();

        var result = await new DeleteAllDataHandler(Context, OwnerAccessorStub.SignedIn())
            .Handle(new DeleteAllDataRequest(), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue(result.Error?.Description);
        (await Context.Users.CountAsync(u => u.Id == member)).ShouldBe(0);
        Context.ChangeTracker.Clear();
        (await Context.Transactions.SingleAsync(t => t.Id == theirTransaction.Id)).ActorUserId.ShouldBeNull();
    }

    [PostgresFact]
    public async Task Handle_RemovesAnAccountAnotherUsersTransferPointsAt()
    {
        // TargetAccountId is a plain reference with no cascade
        const string me = OwnerAccessorStub.DefaultOwner;
        var myFamily = new Family { Id = Guid.NewGuid(), Name = "Mine", OwnerId = me };
        var myAccount = new Account
        {
            Id = Guid.NewGuid(), FamilyId = myFamily.Id, OwnerId = me,
            Name = "Mine", Type = AccountType.Checking, Currency = "USD"
        };
        var theirFamily = new Family { Id = Guid.NewGuid(), Name = "Theirs", OwnerId = "somebody-else" };
        var theirAccount = new Account
        {
            Id = Guid.NewGuid(), FamilyId = theirFamily.Id, OwnerId = "somebody-else",
            Name = "Theirs", Type = AccountType.Checking, Currency = "USD"
        };
        var theirTransfer = new Transaction
        {
            Id = Guid.NewGuid(),
            AccountId = theirAccount.Id,
            TargetAccountId = myAccount.Id,
            OwnerId = "somebody-else",
            Amount = -50,
            Date = new DateTime(2026, 11, 17, 12, 0, 0, DateTimeKind.Utc),
            Description = "To you",
            Type = TransactionType.Transfer
        };
        Context.Families.AddRange(myFamily, theirFamily);
        Context.Accounts.AddRange(myAccount, theirAccount);
        Context.Transactions.Add(theirTransfer);
        await Context.SaveChangesAsync();

        var result = await new DeleteAllDataHandler(Context, OwnerAccessorStub.SignedIn())
            .Handle(new DeleteAllDataRequest(), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue(result.Error?.Description);
        (await Context.Accounts.CountAsync(a => a.Id == myAccount.Id)).ShouldBe(0);
        Context.ChangeTracker.Clear();
        (await Context.Transactions.SingleAsync(t => t.Id == theirTransfer.Id)).TargetAccountId.ShouldBeNull();
    }

    /// <summary>One household of the caller: an account, a category, a member and a transaction using all three.</summary>
    private async Task<(Guid Account, Guid Category, Guid Member)> SeedCallerWithOneCategorizedTransaction()
    {
        const string me = OwnerAccessorStub.DefaultOwner;
        var family = new Family { Id = Guid.NewGuid(), Name = "Mine", OwnerId = me };
        var account = new Account
        {
            Id = Guid.NewGuid(), FamilyId = family.Id, OwnerId = me,
            Name = "Checking", Type = AccountType.Checking, Currency = "USD"
        };
        var category = new Category
        {
            Id = Guid.NewGuid(), OwnerId = me, Name = "Groceries", Type = TransactionType.Expense
        };
        var member = new User
        {
            Id = Guid.NewGuid(), FamilyId = family.Id, OwnerId = me,
            KeycloakSubject = me, Email = "me@example.com", DisplayName = "Me"
        };

        Context.Families.Add(family);
        Context.Accounts.Add(account);
        Context.Categories.Add(category);
        Context.Users.Add(member);
        Context.Transactions.Add(new Transaction
        {
            Id = Guid.NewGuid(),
            AccountId = account.Id,
            CategoryId = category.Id,
            ActorUserId = member.Id,
            OwnerId = me,
            Amount = -10,
            Date = new DateTime(2026, 11, 17, 12, 0, 0, DateTimeKind.Utc),
            Description = "Bread",
            Type = TransactionType.Expense
        });
        await Context.SaveChangesAsync();

        return (account.Id, category.Id, member.Id);
    }
}
