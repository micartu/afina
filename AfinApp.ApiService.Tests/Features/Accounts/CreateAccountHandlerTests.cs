using AfinApp.ApiService.Features.Accounts;
using AfinApp.ApiService.Features.Accounts.Requests;
using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Entities;
using FluentValidation;
using FluentValidation.Results;
using Microsoft.EntityFrameworkCore;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Accounts;

public class CreateAccountHandlerTests
{
    private readonly IOwnerAccessor _owner = OwnerAccessorStub.SignedIn();
    private readonly IFamilyResolver _families = Substitute.For<IFamilyResolver>();
    private readonly IValidator<IAccountRequest> _validator = Substitute.For<IValidator<IAccountRequest>>();

    [Fact]
    public async Task Handle_WhenValidationFails_ReturnsFailureWithoutSaving()
    {
        using var context = TestContext.Create();
        var handler = new CreateAccountHandler(context, _validator, _families, _owner);
        var request = new CreateAccountRequest(Guid.NewGuid(), "", AccountType.Checking, "USD", 0m);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult([new ValidationFailure("Name", "Name is required")]));

        var result = await handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Validation.Failed");
        (await context.Accounts.CountAsync()).ShouldBe(0);
    }

    [Fact]
    public async Task Handle_WhenValid_PutsTheAccountInTheCallersFamily()
    {
        using var context = TestContext.Create();
        var myFamily = Guid.NewGuid();
        _families.ResolveFamilyIdAsync(Arg.Any<CancellationToken>()).Returns(myFamily);
        _validator.ValidateAsync(Arg.Any<IAccountRequest>(), Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());

        var handler = new CreateAccountHandler(context, _validator, _families, _owner);
        // the client asks for somebody else's family; the handler must ignore it
        var request = new CreateAccountRequest(Guid.NewGuid(), "Savings", AccountType.Savings, "USD", 100m);

        var result = await handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.Name.ShouldBe("Savings");
        result.Value.Currency.ShouldBe("USD");
        result.Value.FamilyId.ShouldBe(myFamily);
        result.Value.OwnerId.ShouldBe(OwnerAccessorStub.DefaultOwner);
        (await context.Accounts.CountAsync()).ShouldBe(1);
    }

    [Fact]
    public async Task Handle_WhenCreditCard_PersistsTheLimit()
    {
        using var context = TestContext.Create();
        _families.ResolveFamilyIdAsync(Arg.Any<CancellationToken>()).Returns(Guid.NewGuid());
        _validator.ValidateAsync(Arg.Any<IAccountRequest>(), Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());

        var handler = new CreateAccountHandler(context, _validator, _families, _owner);
        var request = new CreateAccountRequest(
            Guid.NewGuid(), "Visa Gold", AccountType.CreditCard, "EUR", 0m, CreditLimit: 5000m);

        var result = await handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value!.CreditLimit.ShouldBe(5000m);
        (await context.Accounts.SingleAsync()).CreditLimit.ShouldBe(5000m);
    }

    [Fact]
    public async Task Handle_WhenTheKindIsNotACreditCard_DropsTheLimit()
    {
        using var context = TestContext.Create();
        _families.ResolveFamilyIdAsync(Arg.Any<CancellationToken>()).Returns(Guid.NewGuid());
        _validator.ValidateAsync(Arg.Any<IAccountRequest>(), Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());

        var handler = new CreateAccountHandler(context, _validator, _families, _owner);
        var request = new CreateAccountRequest(
            Guid.NewGuid(), "Cash", AccountType.Cash, "EUR", 0m, CreditLimit: 5000m);

        var result = await handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value!.CreditLimit.ShouldBeNull();
        (await context.Accounts.SingleAsync()).CreditLimit.ShouldBeNull();
    }
}
