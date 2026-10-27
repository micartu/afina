using AfinApp.ApiService.Features.Categories;
using AfinApp.ApiService.Features.Categories.Requests;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Categories;

public class GetCategoryByIdHandlerTests
{
    private readonly ICategoryRelevantContext _context = Substitute.For<ICategoryRelevantContext>();
    private readonly GetCategoryByIdHandler _handler;

    public GetCategoryByIdHandlerTests()
    {
        _handler = new GetCategoryByIdHandler(_context);
    }

    [Fact]
    public async Task Handle_WhenNotFound_ReturnsNotFoundError()
    {
        var categoryId = Guid.NewGuid();
        _context.Categories.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Category?>((Category?)null));

        var result = await _handler.Handle(new GetCategoryByIdRequest(categoryId), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Category.NotFound");
    }

    [Fact]
    public async Task Handle_WhenExists_ReturnsCategoryResponse()
    {
        var category = new Category
        {
            Id = Guid.NewGuid(),
            Name = "Utilities"
        };

        _context.Categories.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Category?>(category));

        var result = await _handler.Handle(new GetCategoryByIdRequest(category.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.Id.ShouldBe(category.Id);
        result.Value.Name.ShouldBe("Utilities");
    }
}