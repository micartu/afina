using AfinApp.ApiService.Features.Families;
using AfinApp.ApiService.Features.Families.Requests;
using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Entities;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Families;

public class GetAllFamiliesHandlerTests
{
    private readonly IOwnerAccessor _owner = OwnerAccessorStub.SignedIn();

    [Fact]
    public async Task Handle_ReturnsOnlyTheCallersFamilies()
    {
        using var context = TestContext.Create();
        var smiths = new Family
        {
            Id = Guid.NewGuid(),
            OwnerId = OwnerAccessorStub.DefaultOwner,
            Name = "Smith Household"
        };
        var does = new Family
        {
            Id = Guid.NewGuid(),
            OwnerId = OwnerAccessorStub.DefaultOwner,
            Name = "Doe Household"
        };
        var somebodyElses = new Family
        {
            Id = Guid.NewGuid(),
            OwnerId = "somebody-else",
            Name = "Their Household"
        };
        context.Families.AddRange(smiths, does, somebodyElses);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new GetAllFamiliesHandler(context, _owner);
        var result = await handler.Handle(new GetAllFamiliesRequest(), CancellationToken.None);

        var responses = result.ToList();
        responses.Count.ShouldBe(2);
        responses.Single(x => x.Name == "Smith Household").Id.ShouldBe(smiths.Id);
        responses.Single(x => x.Name == "Doe Household").Id.ShouldBe(does.Id);
    }

    [Fact]
    public async Task Handle_WhenTheCallerIsAnonymous_ReturnsNothing()
    {
        using var context = TestContext.Create();
        context.Families.Add(new Family
        {
            Id = Guid.NewGuid(),
            OwnerId = OwnerAccessorStub.DefaultOwner,
            Name = "Smith Household"
        });
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new GetAllFamiliesHandler(context, OwnerAccessorStub.Anonymous());
        var result = await handler.Handle(new GetAllFamiliesRequest(), CancellationToken.None);

        result.ShouldBeEmpty();
    }
}
