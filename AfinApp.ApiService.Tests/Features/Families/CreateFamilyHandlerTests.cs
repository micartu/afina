using AfinApp.ApiService.Features.Families;
using AfinApp.ApiService.Features.Families.Requests;
using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Entities;
using FluentValidation;
using FluentValidation.Results;
using Microsoft.EntityFrameworkCore;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Families;

public class CreateFamilyHandlerTests
{
    private readonly IOwnerAccessor _owner = OwnerAccessorStub.SignedIn();
    private readonly IValidator<IFamilyRequest> _validator = Substitute.For<IValidator<IFamilyRequest>>();

    [Fact]
    public async Task Handle_WhenValidationFails_ReturnsFailureWithoutSaving()
    {
        using var context = TestContext.Create();
        var handler = new CreateFamilyHandler(context, _validator, _owner);
        var request = new CreateFamilyRequest(string.Empty);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult([new ValidationFailure("Name", "Name is required")]));

        var result = await handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Validation.Failed");
        (await context.Families.CountAsync()).ShouldBe(0);
    }

    [Fact]
    public async Task Handle_ValidRequest_CreatesFamilyForTheCaller()
    {
        using var context = TestContext.Create();
        _validator.ValidateAsync(Arg.Any<IFamilyRequest>(), Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());

        var handler = new CreateFamilyHandler(context, _validator, _owner);
        var result = await handler.Handle(new CreateFamilyRequest("Smith Household"), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.Name.ShouldBe("Smith Household");
        result.Value.OwnerId.ShouldBe(OwnerAccessorStub.DefaultOwner);
        (await context.Families.CountAsync()).ShouldBe(1);
    }
}
