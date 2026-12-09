using AfinApp.ApiService.Features.Transactions;
using AfinApp.ApiService.Features.Transactions.Requests;
using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Entities;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Transactions;

public class TransactionActorGuardTests
{
    private readonly IOwnerAccessor _owner = OwnerAccessorStub.SignedIn();

    private static CreateTransactionRequest RequestWithActor(Guid? actorId) => new(
        Guid.NewGuid(), null, actorId, -10m, DateTime.UtcNow, "Coffee", TransactionType.Expense, null);

    [Fact]
    public async Task WhenNoMemberIsAttributed_NoViolation()
    {
        using var context = TestContext.Create();
        var guard = new TransactionActorGuard(context, _owner);

        var violation = await guard.FindViolationAsync(RequestWithActor(null), CancellationToken.None);

        violation.ShouldBeNull();
    }

    [Fact]
    public async Task WhenTheMemberBelongsToTheCaller_NoViolation()
    {
        using var context = TestContext.Create();
        var member = new User
        {
            Id = Guid.NewGuid(),
            FamilyId = Guid.NewGuid(),
            OwnerId = OwnerAccessorStub.DefaultOwner,
            Email = "a@b.c",
            DisplayName = "Anna"
        };
        context.Users.Add(member);
        await context.SaveChangesAsync(CancellationToken.None);

        var guard = new TransactionActorGuard(context, _owner);
        var violation = await guard.FindViolationAsync(RequestWithActor(member.Id), CancellationToken.None);

        violation.ShouldBeNull();
    }

    /// The whole point of accepting a client-chosen member id (see CreateUserRequest.Id): the
    /// import stamps that id on its transactions before the member exists on the server, and the
    /// guard is what rejected every one of them with "The family member does not belong to your
    /// family". Once the member is created under that id, the transactions are accepted.
    [Fact]
    public async Task WhenTheMemberKeptTheIdTheClientMinted_TransactionsAreAccepted()
    {
        using var context = TestContext.Create();
        var clientMintedId = Guid.NewGuid();

        // the transaction the import wrote offline, naming a member the server does not have yet
        var guard = new TransactionActorGuard(context, _owner);
        var before = await guard.FindViolationAsync(
            RequestWithActor(clientMintedId), CancellationToken.None);
        before.ShouldNotBeNull();

        // `--sync` creates the member with the id the client already used
        context.Users.Add(new User
        {
            Id = clientMintedId,
            FamilyId = Guid.NewGuid(),
            OwnerId = OwnerAccessorStub.DefaultOwner,
            Email = "olga@local.afina",
            DisplayName = "Olga"
        });
        await context.SaveChangesAsync(CancellationToken.None);

        var after = await guard.FindViolationAsync(
            RequestWithActor(clientMintedId), CancellationToken.None);
        after.ShouldBeNull();
    }

    [Fact]
    public async Task WhenTheMemberBelongsToSomebodyElse_ItIsRejected()
    {
        using var context = TestContext.Create();
        var somebodyElse = new User
        {
            Id = Guid.NewGuid(),
            FamilyId = Guid.NewGuid(),
            OwnerId = "somebody-else",
            Email = "x@y.z",
            DisplayName = "Stranger"
        };
        context.Users.Add(somebodyElse);
        await context.SaveChangesAsync(CancellationToken.None);

        var guard = new TransactionActorGuard(context, _owner);
        var violation = await guard.FindViolationAsync(RequestWithActor(somebodyElse.Id), CancellationToken.None);

        violation.ShouldNotBeNull();
    }

    [Fact]
    public async Task WhenTheCallerIsAnonymous_ItIsRejected()
    {
        using var context = TestContext.Create();
        var guard = new TransactionActorGuard(context, OwnerAccessorStub.Anonymous());

        var violation = await guard.FindViolationAsync(RequestWithActor(Guid.NewGuid()), CancellationToken.None);

        violation.ShouldNotBeNull();
        violation!.Code.ShouldBe("Auth.Unauthorized");
    }
}
