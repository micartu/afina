using AfinApp.ApiService.Features.Categories;
using AfinApp.ApiService.Features.Categories.Requests;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using AfinApp.Data.Shared;
using FluentValidation;
using FluentValidation.Results;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Categories;

public class UpdateCategoryHandlerTests
{
    private readonly ICategoryRelevantContext _context = Substitute.For<ICategoryRelevantContext>();
    private readonly IValidator<ICategoryRequest> _validator = Substitute.For<IValidator<ICategoryRequest>>();
    private readonly UpdateCategoryHandler _handler;

    public UpdateCategoryHandlerTests()
    {
        _handler = new UpdateCategoryHandler(_context, _validator);
    }

    [Fact]
    public async Task Handle_WhenValidationFails_ReturnsFailureWithoutSaving()
    {
        var request = new UpdateCategoryRequest(Guid.NewGuid(), "", TransactionType.Expense, "#FF0000");
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult([new ValidationFailure("Name", "Name is required")]));

        var result = await _handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Type.ShouldBe(ErrorType.Validation);
        result.Error.Code.ShouldBe("Validation.Failed");
        await _context.DidNotReceive().SaveChangesAsync(Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Handle_WhenCategoryNotFound_ReturnsNotFoundError()
    {
        var request = new UpdateCategoryRequest(Guid.NewGuid(), "Groceries", TransactionType.Expense, "#FF0000");
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());
        _context.Categories.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Category?>((Category?)null));

        var result = await _handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Category.NotFound");
        await _context.DidNotReceive().SaveChangesAsync(Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Handle_WhenCategoryExists_UpdatesPropertiesAndSaves()
    {
        var category = new Category { Id = Guid.NewGuid(), Name = "Old Name", Type = TransactionType.Income, HexColor = "#000000" };
        var request = new UpdateCategoryRequest(category.Id, "Groceries", TransactionType.Expense, "#FF0000");
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());
        _context.Categories.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Category?>(category));
        _context.SaveChangesAsync(Arg.Any<CancellationToken>())
            .Returns(Task.FromResult(1));

        var result = await _handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.Id.ShouldBe(category.Id);
        result.Value.Name.ShouldBe("Groceries");
        result.Value.Type.ShouldBe(TransactionType.Expense);
        result.Value.HexColor.ShouldBe("#FF0000");
        await _context.Received(1).SaveChangesAsync(Arg.Any<CancellationToken>());
    }
}
