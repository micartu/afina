using AfinApp.ApiService.Features.Categories;
using AfinApp.ApiService.Features.Categories.Requests;
using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Entities;
using AfinApp.Data.Shared;
using FluentValidation;
using FluentValidation.Results;
using Microsoft.EntityFrameworkCore;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Categories;

public class UpdateCategoryHandlerTests
{
    private readonly IOwnerAccessor _owner = OwnerAccessorStub.SignedIn();
    private readonly IValidator<ICategoryRequest> _validator = Substitute.For<IValidator<ICategoryRequest>>();

    [Fact]
    public async Task Handle_WhenValidationFails_ReturnsFailureWithoutSaving()
    {
        using var context = TestContext.Create();
        var handler = new UpdateCategoryHandler(context, _validator, _owner);
        var request = new UpdateCategoryRequest(Guid.NewGuid(), "", TransactionType.Expense, "#FF0000");
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult([new ValidationFailure("Name", "Name is required")]));

        var result = await handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Type.ShouldBe(ErrorType.Validation);
        result.Error.Code.ShouldBe("Validation.Failed");
        (await context.Categories.CountAsync()).ShouldBe(0);
    }

    [Fact]
    public async Task Handle_WhenCategoryNotFound_ReturnsNotFoundError()
    {
        using var context = TestContext.Create();
        var handler = new UpdateCategoryHandler(context, _validator, _owner);
        var request = new UpdateCategoryRequest(Guid.NewGuid(), "Groceries", TransactionType.Expense, "#FF0000");
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());

        var result = await handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Category.NotFound");
    }

    [Fact]
    public async Task Handle_WhenCategoryExists_UpdatesPropertiesAndSaves()
    {
        using var context = TestContext.Create();
        var category = new Category
        {
            Id = Guid.NewGuid(),
            OwnerId = OwnerAccessorStub.DefaultOwner,
            Name = "Old Name",
            Type = TransactionType.Income,
            HexColor = "#000000"
        };
        context.Categories.Add(category);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new UpdateCategoryHandler(context, _validator, _owner);
        var request = new UpdateCategoryRequest(category.Id, "Groceries", TransactionType.Expense, "#FF0000");
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());

        var result = await handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.Id.ShouldBe(category.Id);
        result.Value.Name.ShouldBe("Groceries");
        result.Value.Type.ShouldBe(TransactionType.Expense);
        result.Value.HexColor.ShouldBe("#FF0000");
    }

    [Fact]
    public async Task Handle_WhenTheCategoryBelongsToSomebodyElse_ReportsNotFound()
    {
        using var context = TestContext.Create();
        var category = new Category
        {
            Id = Guid.NewGuid(),
            OwnerId = "somebody-else",
            Name = "Their Name",
            Type = TransactionType.Income,
            HexColor = "#000000"
        };
        context.Categories.Add(category);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new UpdateCategoryHandler(context, _validator, _owner);
        var request = new UpdateCategoryRequest(category.Id, "Hijacked", TransactionType.Expense, "#FF0000");
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());

        var result = await handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error!.Code.ShouldBe("Category.NotFound");
        context.ChangeTracker.Clear();
        (await context.Categories.SingleAsync(c => c.Id == category.Id)).Name.ShouldBe("Their Name");
    }
}
