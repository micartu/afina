using AfinApp.ApiService.Features.Categories;
using AfinApp.ApiService.Features.Categories.Requests;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Categories;

public class DeleteCategoryHandlerTests
{
    private readonly ICategoryRelevantContext _context = Substitute.For<ICategoryRelevantContext>();
    private readonly DeleteCategoryHandler _handler;

    public DeleteCategoryHandlerTests()
    {
        _handler = new DeleteCategoryHandler(_context);
    }

    [Fact]
    public async Task Handle_WhenCategoryDoesNotExist_ReturnsNotFound()
    {
        var id = Guid.NewGuid();
        _context.Categories.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Category?>((Category?)null));

        var result = await _handler.Handle(new DeleteCategoryRequest(id), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Category.NotFound");
        await _context.DidNotReceive().SaveChangesAsync(Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Handle_WhenCategoryExists_RemovesAndSaves()
    {
        var category = new Category { Id = Guid.NewGuid(), Name = "Groceries", Type = TransactionType.Expense, HexColor = "#FF0000" };
        _context.Categories.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Category?>(category));
        _context.SaveChangesAsync(Arg.Any<CancellationToken>())
            .Returns(Task.FromResult(1));

        var result = await _handler.Handle(new DeleteCategoryRequest(category.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        _context.Categories.Received(1).Remove(category);
        await _context.Received(1).SaveChangesAsync(Arg.Any<CancellationToken>());
    }
}
