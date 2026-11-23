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
