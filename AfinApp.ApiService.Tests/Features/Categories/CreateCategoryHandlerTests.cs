using AfinApp.ApiService.Features.Categories;
using AfinApp.ApiService.Features.Categories.Requests;
using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Entities;
using FluentValidation;
using FluentValidation.Results;
using Microsoft.EntityFrameworkCore;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Categories;

public class CreateCategoryHandlerTests
{
    private readonly IOwnerAccessor _owner = OwnerAccessorStub.SignedIn();
    private readonly IValidator<ICategoryRequest> _validator = Substitute.For<IValidator<ICategoryRequest>>();

    [Fact]
    public async Task Handle_WhenValidationFails_ReturnsFailureWithoutSaving()
    {
        using var context = TestContext.Create();
        var handler = new CreateCategoryHandler(context, _validator, _owner);
        var request = new CreateCategoryRequest("", TransactionType.Expense, "#FF0000");
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult([new ValidationFailure("Name", "Name is required")]));

        var result = await handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Validation.Failed");
        (await context.Categories.CountAsync()).ShouldBe(0);
    }

    [Fact]
    public async Task Handle_WhenValid_CreatesCategoryForTheCaller()
    {
        using var context = TestContext.Create();
        _validator.ValidateAsync(Arg.Any<ICategoryRequest>(), Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());

        var handler = new CreateCategoryHandler(context, _validator, _owner);
        var result = await handler.Handle(new CreateCategoryRequest("Groceries", TransactionType.Expense, "#FF0000"), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.Name.ShouldBe("Groceries");
        result.Value.Type.ShouldBe(TransactionType.Expense);
        result.Value.HexColor.ShouldBe("#FF0000");
        result.Value.OwnerId.ShouldBe(OwnerAccessorStub.DefaultOwner);
        (await context.Categories.CountAsync()).ShouldBe(1);
    }
}
