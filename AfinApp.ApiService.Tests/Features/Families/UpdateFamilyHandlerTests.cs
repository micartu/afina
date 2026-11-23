using AfinApp.ApiService.Features.Families;
using AfinApp.ApiService.Features.Families.Requests;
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

namespace AfinApp.ApiService.Tests.Features.Families;

public class UpdateFamilyHandlerTests
{
    private readonly IOwnerAccessor _owner = OwnerAccessorStub.SignedIn();
    private readonly IValidator<IFamilyRequest> _validator = Substitute.For<IValidator<IFamilyRequest>>();

    [Fact]
    public async Task Handle_WhenValidationFails_ReturnsFailureWithoutSaving()
    {
        using var context = TestContext.Create();
        var handler = new UpdateFamilyHandler(context, _validator, _owner);
        var request = new UpdateFamilyRequest(Guid.NewGuid(), "");
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult([new ValidationFailure("Name", "Name is required")]));

        var result = await handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Type.ShouldBe(ErrorType.Validation);
        result.Error.Code.ShouldBe("Validation.Failed");
        (await context.Families.CountAsync()).ShouldBe(0);
    }

    [Fact]
    public async Task Handle_WhenFamilyNotFound_ReturnsNotFoundError()
    {
        using var context = TestContext.Create();
        var handler = new UpdateFamilyHandler(context, _validator, _owner);
        var request = new UpdateFamilyRequest(Guid.NewGuid(), "Smith Household");
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());

        var result = await handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Family.NotFound");
    }

    [Fact]
    public async Task Handle_WhenFamilyExists_UpdatesNameAndSaves()
    {
        using var context = TestContext.Create();
        var family = new Family
        {
            Id = Guid.NewGuid(),
            OwnerId = OwnerAccessorStub.DefaultOwner,
            Name = "Old Name"
        };
        context.Families.Add(family);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new UpdateFamilyHandler(context, _validator, _owner);
        var request = new UpdateFamilyRequest(family.Id, "Smith Household");
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());

        var result = await handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.Id.ShouldBe(family.Id);
        result.Value.Name.ShouldBe("Smith Household");
    }

    [Fact]
    public async Task Handle_WhenTheFamilyBelongsToSomebodyElse_ReportsNotFound()
    {
        using var context = TestContext.Create();
        var family = new Family
        {
            Id = Guid.NewGuid(),
            OwnerId = "somebody-else",
            Name = "Their Household"
        };
        context.Families.Add(family);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new UpdateFamilyHandler(context, _validator, _owner);
        var request = new UpdateFamilyRequest(family.Id, "Hijacked");
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());

        var result = await handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error!.Code.ShouldBe("Family.NotFound");
        context.ChangeTracker.Clear();
        (await context.Families.SingleAsync(f => f.Id == family.Id)).Name.ShouldBe("Their Household");
    }
}
