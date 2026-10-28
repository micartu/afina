using AfinApp.ApiService.Features.Categories;
using AfinApp.ApiService.Features.Categories.Requests;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using Microsoft.EntityFrameworkCore;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Categories;

public class GetAllCategoriesHandlerTests
{
    private readonly ICategoryRelevantContext _context = Substitute.For<ICategoryRelevantContext>();
    private readonly DbSet<Category> _categories = Substitute.For<DbSet<Category>, IAsyncEnumerable<Category>>();
    private readonly GetAllCategoriesHandler _handler;

    public GetAllCategoriesHandlerTests()
    {
        _context.Categories.Returns(_categories);
        _handler = new GetAllCategoriesHandler(_context);
    }

    [Fact]
    public async Task Handle_WhenCategoriesExist_ReturnsAllCategoriesMapped()
    {
        var groceries = new Category { Id = Guid.NewGuid(), Name = "Groceries", Type = TransactionType.Expense, HexColor = "#FF0000" };
        var salary = new Category { Id = Guid.NewGuid(), Name = "Salary", Type = TransactionType.Income, HexColor = "#00FF00" };
        ((IAsyncEnumerable<Category>)_categories).GetAsyncEnumerator(Arg.Any<CancellationToken>())
            .Returns(new AsyncEnumeratorStub<Category>(new[] { groceries, salary }));

        var result = await _handler.Handle(new GetAllCategoriesRequest(), CancellationToken.None);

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
        ((IAsyncEnumerable<Category>)_categories).GetAsyncEnumerator(Arg.Any<CancellationToken>())
            .Returns(new AsyncEnumeratorStub<Category>(Array.Empty<Category>()));

        var result = await _handler.Handle(new GetAllCategoriesRequest(), CancellationToken.None);

        result.ShouldBeEmpty();
    }
}
