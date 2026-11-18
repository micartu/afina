using AfinApp.ApiService.Features.Transactions;
using AfinApp.ApiService.Features.Transactions.Requests;
using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using Microsoft.EntityFrameworkCore;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Transactions;

public class TransactionActorGuardTests
{
    private readonly IFamilyRelevantContext _context = Substitute.For<IFamilyRelevantContext>();
    private readonly IFamilyLookup _families = Substitute.For<IFamilyLookup>();
    private readonly DbSet<User> _users = Substitute.For<DbSet<User>, IAsyncEnumerable<User>>();
    private readonly TransactionActorGuard _guard;

    public TransactionActorGuardTests()
    {
        _context.Users.Returns(_users);
        _guard = new TransactionActorGuard(_context, _families);
    }

    private static CreateTransactionRequest RequestWithActor(Guid? actorId) => new(
        Guid.NewGuid(), null, actorId, -10m, DateTime.UtcNow, "Coffee", TransactionType.Expense, null);

    [Fact]
    public async Task WhenNoMemberIsAttributed_NoViolation()
    {
        var violation = await _guard.FindViolationAsync(
            RequestWithActor(null), CancellationToken.None);

        violation.ShouldBeNull();
    }

    [Fact]
    public async Task WhenTheMemberBelongsToTheFamily_NoViolation()
    {
        var familyId = Guid.NewGuid();
        var member = new User { Id = Guid.NewGuid(), FamilyId = familyId, Email = "a@b.c", DisplayName = "Anna" };
        _families.FindFamilyIdAsync(Arg.Any<CancellationToken>()).Returns(familyId);
        ((IAsyncEnumerable<User>)_users).GetAsyncEnumerator(Arg.Any<CancellationToken>())
            .Returns(new AsyncEnumeratorStub<User>(new[] { member }));

        var violation = await _guard.FindViolationAsync(
            RequestWithActor(member.Id), CancellationToken.None);

        violation.ShouldBeNull();
    }

    [Fact]
    public async Task WhenTheMemberBelongsToAnotherFamily_ItIsRejected()
    {
        var mine = Guid.NewGuid();
        var somebodyElse = new User
        {
            Id = Guid.NewGuid(),
            FamilyId = Guid.NewGuid(),
            Email = "x@y.z",
            DisplayName = "Stranger"
        };
        _families.FindFamilyIdAsync(Arg.Any<CancellationToken>()).Returns(mine);
        ((IAsyncEnumerable<User>)_users).GetAsyncEnumerator(Arg.Any<CancellationToken>())
            .Returns(new AsyncEnumeratorStub<User>(new[] { somebodyElse }));

        var violation = await _guard.FindViolationAsync(
            RequestWithActor(somebodyElse.Id), CancellationToken.None);

        violation.ShouldNotBeNull();
    }
}
