using AfinApp.ApiService.Features.Categories;
using AfinApp.ApiService.Features.Categories.Requests;
using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Entities;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Categories;

public class GetCategoryByIdHandlerTests
{
    private readonly IOwnerAccessor _owner = OwnerAccessorStub.SignedIn();

    [Fact]
    public async Task Handle_WhenNotFound_ReturnsNotFoundError()
    {
        using var context = TestContext.Create();
        var handler = new GetCategoryByIdHandler(context, _owner);

        var result = await handler.Handle(new GetCategoryByIdRequest(Guid.NewGuid()), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Category.NotFound");
    }

    [Fact]
    public async Task Handle_WhenExists_ReturnsCategoryResponse()
    {
        using var context = TestContext.Create();
        var category = new Category
        {
            Id = Guid.NewGuid(),
            OwnerId = OwnerAccessorStub.DefaultOwner,
            Name = "Utilities"
        };
        context.Categories.Add(category);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new GetCategoryByIdHandler(context, _owner);
        var result = await handler.Handle(new GetCategoryByIdRequest(category.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.Id.ShouldBe(category.Id);
        result.Value.Name.ShouldBe("Utilities");
    }

    [Fact]
    public async Task Handle_WhenTheCategoryBelongsToSomebodyElse_ReportsNotFound()
    {
        using var context = TestContext.Create();
        var category = new Category
        {
            Id = Guid.NewGuid(),
            OwnerId = "somebody-else",
            Name = "Their Category"
        };
        context.Categories.Add(category);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new GetCategoryByIdHandler(context, _owner);
        var result = await handler.Handle(new GetCategoryByIdRequest(category.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error!.Code.ShouldBe("Category.NotFound");
    }
}
