using AfinApp.ApiService.Features.Families;
using AfinApp.ApiService.Features.Families.Requests;
using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Entities;
using Microsoft.EntityFrameworkCore;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Families;

public class DeleteFamilyHandlerTests
{
    private readonly IOwnerAccessor _owner = OwnerAccessorStub.SignedIn();

    [Fact]
    public async Task Handle_WhenFamilyDoesNotExist_ReturnsNotFound()
    {
        using var context = TestContext.Create();
        var handler = new DeleteFamilyHandler(context, _owner);

        var result = await handler.Handle(new DeleteFamilyRequest(Guid.NewGuid()), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Family.NotFound");
    }

    [Fact]
    public async Task Handle_WhenFamilyExists_RemovesItAndItsMembers()
    {
        using var context = TestContext.Create();
        var family = new Family
        {
            Id = Guid.NewGuid(),
            OwnerId = OwnerAccessorStub.DefaultOwner,
            Name = "Smith Household"
        };
        var member = new User
        {
            Id = Guid.NewGuid(),
            FamilyId = family.Id,
            OwnerId = OwnerAccessorStub.DefaultOwner,
            Email = "anna@example.com",
            DisplayName = "Anna"
        };
        context.Families.Add(family);
        context.Users.Add(member);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new DeleteFamilyHandler(context, _owner);
        var result = await handler.Handle(new DeleteFamilyRequest(family.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        // no cascade is configured, so the members have to be removed explicitly
        (await context.Families.CountAsync()).ShouldBe(0);
        (await context.Users.CountAsync()).ShouldBe(0);
    }

    [Fact]
    public async Task Handle_WhenTheFamilyBelongsToSomebodyElse_LeavesItAlone()
    {
        using var context = TestContext.Create();
        var family = new Family
        {
            Id = Guid.NewGuid(),
            OwnerId = "somebody-else",
            Name = "Their Household"
        };
        context.Families.Add(family);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new DeleteFamilyHandler(context, _owner);
        var result = await handler.Handle(new DeleteFamilyRequest(family.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error!.Code.ShouldBe("Family.NotFound");
        (await context.Families.CountAsync()).ShouldBe(1);
    }
}
