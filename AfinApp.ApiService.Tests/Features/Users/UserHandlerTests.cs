using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Features.Users.Requests;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Entities;
using Microsoft.EntityFrameworkCore;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Users;

public class GetAllUsersHandlerTests
{
    private readonly IOwnerAccessor _owner = OwnerAccessorStub.SignedIn();

    [Fact]
    public async Task Handle_WhenTheCallerIsAnonymous_ReturnsNoMembers()
    {
        using var context = TestContext.Create();
        var handler = new GetAllUsersHandler(context, OwnerAccessorStub.Anonymous());

        var result = (await handler.Handle(new GetAllUsersRequest(), CancellationToken.None)).ToList();

        result.ShouldBeEmpty();
    }

    [Fact]
    public async Task Handle_ReturnsOnlyTheCallersOwnMembers()
    {
        using var context = TestContext.Create();
        var familyId = Guid.NewGuid();
        var michael = new User
        {
            Id = Guid.NewGuid(),
            FamilyId = familyId,
            OwnerId = OwnerAccessorStub.DefaultOwner,
            Email = "michael@example.com",
            DisplayName = "Michael"
        };
        var somebodyElse = new User
        {
            Id = Guid.NewGuid(),
            FamilyId = Guid.NewGuid(),
            OwnerId = "somebody-else",
            Email = "x@example.com",
            DisplayName = "Stranger"
        };
        context.Users.AddRange(michael, somebodyElse);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new GetAllUsersHandler(context, _owner);
        var result = (await handler.Handle(new GetAllUsersRequest(), CancellationToken.None)).ToList();

        result.Count.ShouldBe(1);
        result[0].Id.ShouldBe(michael.Id);
        result[0].FamilyId.ShouldBe(familyId);
        result[0].DisplayName.ShouldBe("Michael");
    }
}

public class CreateUserHandlerTests
{
    private readonly IOwnerAccessor _owner = OwnerAccessorStub.SignedIn();
    private readonly IFamilyResolver _families = Substitute.For<IFamilyResolver>();

    [Fact]
    public async Task Handle_WhenOnlyANameIsGiven_CreatesTheMemberInTheCallersFamily()
    {
        using var context = TestContext.Create();
        var familyId = Guid.NewGuid();
        _families.ResolveFamilyIdAsync(Arg.Any<CancellationToken>()).Returns(familyId);

        var handler = new CreateUserHandler(context, _families, _owner);
        var result = await handler.Handle(new CreateUserRequest(" Anna "), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value!.FamilyId.ShouldBe(familyId);
        // a member who never signs in still needs a stable unique key
        result.Value.Email.ShouldNotBeNullOrEmpty();
        result.Value.DisplayName.ShouldBe("Anna");
        // the member belongs to the caller, so only they can see or delete it
        var stored = await context.Users.SingleAsync();
        stored.FamilyId.ShouldBe(familyId);
        stored.OwnerId.ShouldBe(OwnerAccessorStub.DefaultOwner);
    }

    [Fact]
    public async Task Handle_WhenTheCallerIsAnonymous_IsUnauthorized()
    {
        using var context = TestContext.Create();
        var handler = new CreateUserHandler(context, _families, OwnerAccessorStub.Anonymous());

        var result = await handler.Handle(new CreateUserRequest("Anna"), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error!.Type.ShouldBe(AfinApp.Data.Shared.ErrorType.Unauthorized);
    }

    /// The CLI mints a member id while offline and stamps it on every transaction of that payee.
    /// The member has to keep that id, or those transactions name somebody the API never heard of.
    [Fact]
    public async Task Handle_WhenTheClientSendsAnId_KeepsThatId()
    {
        using var context = TestContext.Create();
        var familyId = Guid.NewGuid();
        _families.ResolveFamilyIdAsync(Arg.Any<CancellationToken>()).Returns(familyId);
        var clientId = Guid.NewGuid();

        var handler = new CreateUserHandler(context, _families, _owner);
        var result = await handler.Handle(
            new CreateUserRequest("Olga", "olga@local.afina", clientId), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value!.Id.ShouldBe(clientId);
        (await context.Users.SingleAsync()).Id.ShouldBe(clientId);
    }

    /// A sync that is retried after the member was already created must not fail: the client
    /// cannot tell the two runs apart, and failing would strand the transactions again.
    [Fact]
    public async Task Handle_WhenTheMemberWithThatIdExists_ReturnsItInsteadOfFailing()
    {
        using var context = TestContext.Create();
        var familyId = Guid.NewGuid();
        _families.ResolveFamilyIdAsync(Arg.Any<CancellationToken>()).Returns(familyId);
        var clientId = Guid.NewGuid();
        context.Users.Add(new User
        {
            Id = clientId,
            FamilyId = familyId,
            OwnerId = OwnerAccessorStub.DefaultOwner,
            Email = "olga@local.afina",
            DisplayName = "Olga"
        });
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new CreateUserHandler(context, _families, _owner);
        var result = await handler.Handle(
            new CreateUserRequest("Olga", "olga@local.afina", clientId), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value!.Id.ShouldBe(clientId);
        (await context.Users.CountAsync()).ShouldBe(1);
    }

    /// An id belonging to somebody else's member must not be handed back: that would let a caller
    /// learn about, and attribute transactions to, a member outside their own family.
    [Fact]
    public async Task Handle_WhenThatIdBelongsToSomebodyElse_IsRejected()
    {
        using var context = TestContext.Create();
        var familyId = Guid.NewGuid();
        _families.ResolveFamilyIdAsync(Arg.Any<CancellationToken>()).Returns(familyId);
        var takenId = Guid.NewGuid();
        context.Users.Add(new User
        {
            Id = takenId,
            FamilyId = Guid.NewGuid(),
            OwnerId = "somebody-else",
            Email = "theirs@example.com",
            DisplayName = "Theirs"
        });
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new CreateUserHandler(context, _families, _owner);
        var result = await handler.Handle(
            new CreateUserRequest("Mine", "mine@local.afina", takenId), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error!.Type.ShouldBe(AfinApp.Data.Shared.ErrorType.Validation);
        (await context.Users.CountAsync()).ShouldBe(1);
    }
}

public class DeleteUserHandlerTests
{
    private readonly IOwnerAccessor _owner = OwnerAccessorStub.SignedIn();

    [Fact]
    public async Task Handle_WhenTheMemberBelongsToSomebodyElse_ReportsNotFound()
    {
        using var context = TestContext.Create();
        var member = new User
        {
            Id = Guid.NewGuid(),
            FamilyId = Guid.NewGuid(),
            OwnerId = "somebody-else",
            Email = "other@example.com",
            DisplayName = "Other"
        };
        context.Users.Add(member);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new DeleteUserHandler(context, _owner);
        var result = await handler.Handle(new DeleteUserRequest(member.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error!.Type.ShouldBe(AfinApp.Data.Shared.ErrorType.NotFound);
        (await context.Users.CountAsync()).ShouldBe(1);
    }

    [Fact]
    public async Task Handle_WhenTheMemberIsTheCallers_RemovesIt()
    {
        using var context = TestContext.Create();
        var member = new User
        {
            Id = Guid.NewGuid(),
            FamilyId = Guid.NewGuid(),
            OwnerId = OwnerAccessorStub.DefaultOwner,
            Email = "anna@example.com",
            DisplayName = "Anna"
        };
        context.Users.Add(member);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new DeleteUserHandler(context, _owner);
        var result = await handler.Handle(new DeleteUserRequest(member.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        (await context.Users.CountAsync()).ShouldBe(0);
    }
}
