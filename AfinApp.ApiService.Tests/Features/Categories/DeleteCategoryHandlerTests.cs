using AfinApp.ApiService.Features.Categories;
using AfinApp.ApiService.Features.Categories.Requests;
using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Entities;
using Microsoft.EntityFrameworkCore;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Categories;

public class DeleteCategoryHandlerTests
{
    private readonly IOwnerAccessor _owner = OwnerAccessorStub.SignedIn();

    [Fact]
    public async Task Handle_WhenCategoryDoesNotExist_ReturnsNotFound()
    {
        using var context = TestContext.Create();
        var handler = new DeleteCategoryHandler(context, _owner);

        var result = await handler.Handle(new DeleteCategoryRequest(Guid.NewGuid()), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Category.NotFound");
    }

    [Fact]
    public async Task Handle_WhenCategoryExists_RemovesAndSaves()
    {
        using var context = TestContext.Create();
        var category = new Category
        {
            Id = Guid.NewGuid(),
            OwnerId = OwnerAccessorStub.DefaultOwner,
            Name = "Groceries",
            Type = TransactionType.Expense,
            HexColor = "#FF0000"
        };
        context.Categories.Add(category);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new DeleteCategoryHandler(context, _owner);
        var result = await handler.Handle(new DeleteCategoryRequest(category.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        (await context.Categories.CountAsync()).ShouldBe(0);
    }

    [Fact]
    public async Task Handle_WhenTheCategoryBelongsToSomebodyElse_LeavesItAlone()
    {
        using var context = TestContext.Create();
        var category = new Category
        {
            Id = Guid.NewGuid(),
            OwnerId = "somebody-else",
            Name = "Their Category",
            Type = TransactionType.Expense,
            HexColor = "#00FF00"
        };
        context.Categories.Add(category);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new DeleteCategoryHandler(context, _owner);
        var result = await handler.Handle(new DeleteCategoryRequest(category.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error!.Code.ShouldBe("Category.NotFound");
        (await context.Categories.CountAsync()).ShouldBe(1);
    }
}
