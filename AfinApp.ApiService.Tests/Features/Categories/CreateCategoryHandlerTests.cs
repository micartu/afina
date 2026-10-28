using AfinApp.ApiService.Features.Categories;
using AfinApp.ApiService.Features.Categories.Requests;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using FluentValidation;
using FluentValidation.Results;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Categories;

public class CreateCategoryHandlerTests
{
    private readonly ICategoryRelevantContext _context = Substitute.For<ICategoryRelevantContext>();
    private readonly IValidator<ICategoryRequest> _validator = Substitute.For<IValidator<ICategoryRequest>>();
    private readonly CreateCategoryHandler _handler;

    public CreateCategoryHandlerTests()
    {
        _handler = new CreateCategoryHandler(_context, _validator);
    }

    [Fact]
    public async Task Handle_WhenValidationFails_ReturnsFailureWithoutSaving()
    {
        var request = new CreateCategoryRequest("", TransactionType.Expense, "#FF0000");
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult([new ValidationFailure("Name", "Name is required")]));

        var result = await _handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Validation.Failed");
        await _context.DidNotReceive().SaveChangesAsync(Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Handle_WhenValid_CreatesCategoryRecord()
    {
        var request = new CreateCategoryRequest("Groceries", TransactionType.Expense, "#FF0000");
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());
        _context.SaveChangesAsync(Arg.Any<CancellationToken>())
            .Returns(Task.FromResult(1));

        var result = await _handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.Name.ShouldBe("Groceries");
        result.Value.Type.ShouldBe(TransactionType.Expense);
        result.Value.HexColor.ShouldBe("#FF0000");
        await _context.Received(1).SaveChangesAsync(Arg.Any<CancellationToken>());
    }
}
