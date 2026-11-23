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
