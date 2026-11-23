using AfinApp.ApiService.Features.Categories;
using AfinApp.ApiService.Features.Categories.Requests;
using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Entities;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Categories;

public class GetAllCategoriesHandlerTests
{
    private readonly IOwnerAccessor _owner = OwnerAccessorStub.SignedIn();

    [Fact]
    public async Task Handle_ReturnsOnlyTheCallersCategories()
    {
        using var context = TestContext.Create();
        var groceries = new Category
        {
            Id = Guid.NewGuid(),
            OwnerId = OwnerAccessorStub.DefaultOwner,
            Name = "Groceries",
            Type = TransactionType.Expense,
            HexColor = "#FF0000"
        };
        var salary = new Category
        {
            Id = Guid.NewGuid(),
            OwnerId = OwnerAccessorStub.DefaultOwner,
            Name = "Salary",
            Type = TransactionType.Income,
            HexColor = "#00FF00"
        };
        var somebodyElses = new Category
        {
            Id = Guid.NewGuid(),
            OwnerId = "somebody-else",
            Name = "Their Category",
            Type = TransactionType.Expense,
            HexColor = "#0000FF"
        };
        context.Categories.AddRange(groceries, salary, somebodyElses);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new GetAllCategoriesHandler(context, _owner);
        var result = await handler.Handle(new GetAllCategoriesRequest(), CancellationToken.None);

        var responses = result.ToList();
        responses.Count.ShouldBe(2);

        var groceriesResponse = responses.Single(x => x.Name == "Groceries");
        groceriesResponse.Id.ShouldBe(groceries.Id);
        groceriesResponse.Type.ShouldBe(TransactionType.Expense);
        groceriesResponse.HexColor.ShouldBe("#FF0000");

        responses.Single(x => x.Name == "Salary").Type.ShouldBe(TransactionType.Income);
    }

    [Fact]
    public async Task Handle_WhenNoCategoriesExist_ReturnsEmptyCollection()
    {
        using var context = TestContext.Create();
        var handler = new GetAllCategoriesHandler(context, _owner);

        var result = await handler.Handle(new GetAllCategoriesRequest(), CancellationToken.None);

        result.ShouldBeEmpty();
    }
}
