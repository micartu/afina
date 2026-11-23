using AfinApp.ApiService.Features.Families;
using AfinApp.ApiService.Features.Families.Requests;
using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Entities;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Families;

public class GetFamilyByIdHandlerTests
{
    private readonly IOwnerAccessor _owner = OwnerAccessorStub.SignedIn();

    [Fact]
    public async Task Handle_WhenFamilyNotFound_ReturnsNotFoundError()
    {
        using var context = TestContext.Create();
        var handler = new GetFamilyByIdHandler(context, _owner);

        var result = await handler.Handle(new GetFamilyByIdRequest(Guid.NewGuid()), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Family.NotFound");
    }

    [Fact]
    public async Task Handle_WhenFamilyExists_ReturnsFamilyResponse()
    {
        using var context = TestContext.Create();
        var family = new Family
        {
            Id = Guid.NewGuid(),
            OwnerId = OwnerAccessorStub.DefaultOwner,
            Name = "Smith Household"
        };
        context.Families.Add(family);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new GetFamilyByIdHandler(context, _owner);
        var result = await handler.Handle(new GetFamilyByIdRequest(family.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.Id.ShouldBe(family.Id);
        result.Value.Name.ShouldBe("Smith Household");
    }

    [Fact]
    public async Task Handle_WhenTheFamilyBelongsToSomebodyElse_ReportsNotFound()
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

        var handler = new GetFamilyByIdHandler(context, _owner);
        var result = await handler.Handle(new GetFamilyByIdRequest(family.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error!.Code.ShouldBe("Family.NotFound");
    }
}
