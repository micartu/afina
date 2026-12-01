using AfinApp.ApiService.Features.Accounts;
using AfinApp.ApiService.Features.Accounts.Requests;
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

namespace AfinApp.ApiService.Tests.Features.Accounts;

public class UpdateAccountHandlerTests
{
    private readonly IOwnerAccessor _owner = OwnerAccessorStub.SignedIn();
    private readonly IValidator<IAccountRequest> _validator = Substitute.For<IValidator<IAccountRequest>>();

    [Fact]
    public async Task Handle_WhenValidationFails_ReturnsFailureWithoutSaving()
    {
        using var context = TestContext.Create();
        var handler = new UpdateAccountHandler(context, _validator, _owner);
        var request = new UpdateAccountRequest(Guid.NewGuid(), Guid.NewGuid(), "", AccountType.Checking, "USD", 0m);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult([new ValidationFailure("Name", "Name is required")]));

        var result = await handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Type.ShouldBe(ErrorType.Validation);
        result.Error.Code.ShouldBe("Validation.Failed");
        (await context.Accounts.CountAsync()).ShouldBe(0);
    }

    [Fact]
    public async Task Handle_WhenAccountNotFound_ReturnsNotFoundError()
    {
        using var context = TestContext.Create();
        var handler = new UpdateAccountHandler(context, _validator, _owner);
        var request = new UpdateAccountRequest(Guid.NewGuid(), Guid.NewGuid(), "Savings", AccountType.Savings, "USD", 100m);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());

        var result = await handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Type.ShouldBe(ErrorType.NotFound);
        result.Error.Code.ShouldBe("Account.NotFound");
    }

    [Fact]
    public async Task Handle_WhenAccountExists_UpdatesPropertiesAndKeepsItInItsFamily()
    {
        using var context = TestContext.Create();
        var myFamily = Guid.NewGuid();
        var account = new Account
        {
            Id = Guid.NewGuid(),
            FamilyId = myFamily,
            OwnerId = OwnerAccessorStub.DefaultOwner,
            Name = "Old Name",
            Type = AccountType.Checking,
            Currency = "USD",
            InitialBalance = 0m
        };
        context.Accounts.Add(account);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new UpdateAccountHandler(context, _validator, _owner);
        // the client names a different family; a rename must not move the account
        var request = new UpdateAccountRequest(account.Id, Guid.NewGuid(), "New Name", AccountType.Savings, "EUR", 500m);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());

        var result = await handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.Id.ShouldBe(account.Id);
        result.Value.FamilyId.ShouldBe(myFamily);
        result.Value.Name.ShouldBe("New Name");
        result.Value.Type.ShouldBe(AccountType.Savings);
        result.Value.Currency.ShouldBe("EUR");
        result.Value.InitialBalance.ShouldBe(500m);
    }

    [Fact]
    public async Task Handle_WhenSwitchingToACreditCard_KeepsTheLimit()
    {
        using var context = TestContext.Create();
        var account = new Account
        {
            Id = Guid.NewGuid(),
            FamilyId = Guid.NewGuid(),
            OwnerId = OwnerAccessorStub.DefaultOwner,
            Name = "Everyday",
            Type = AccountType.Checking,
            Currency = "EUR",
            InitialBalance = 0m
        };
        context.Accounts.Add(account);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new UpdateAccountHandler(context, _validator, _owner);
        var request = new UpdateAccountRequest(
            account.Id, account.FamilyId, "Everyday", AccountType.CreditCard, "EUR", 0m, CreditLimit: 2500m);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());

        var result = await handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value!.Type.ShouldBe(AccountType.CreditCard);
        result.Value.CreditLimit.ShouldBe(2500m);
    }

    [Fact]
    public async Task Handle_WhenSwitchingAwayFromACreditCard_DropsTheLimit()
    {
        using var context = TestContext.Create();
        var account = new Account
        {
            Id = Guid.NewGuid(),
            FamilyId = Guid.NewGuid(),
            OwnerId = OwnerAccessorStub.DefaultOwner,
            Name = "Visa Gold",
            Type = AccountType.CreditCard,
            Currency = "EUR",
            InitialBalance = 0m,
            CreditLimit = 5000m
        };
        context.Accounts.Add(account);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new UpdateAccountHandler(context, _validator, _owner);
        // the client keeps sending the old limit while it switches the kind
        var request = new UpdateAccountRequest(
            account.Id, account.FamilyId, "Visa Gold", AccountType.Checking, "EUR", 0m, CreditLimit: 5000m);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());

        var result = await handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value!.CreditLimit.ShouldBeNull();
        context.ChangeTracker.Clear();
        (await context.Accounts.SingleAsync(a => a.Id == account.Id)).CreditLimit.ShouldBeNull();
    }

    [Fact]
    public async Task Handle_WhenTheAccountBelongsToSomebodyElse_ReportsNotFound()
    {
        using var context = TestContext.Create();
        var account = new Account
        {
            Id = Guid.NewGuid(),
            FamilyId = Guid.NewGuid(),
            OwnerId = "somebody-else",
            Name = "Their Name",
            Type = AccountType.Checking,
            Currency = "USD",
            InitialBalance = 0m
        };
        context.Accounts.Add(account);
        await context.SaveChangesAsync(CancellationToken.None);

        var handler = new UpdateAccountHandler(context, _validator, _owner);
        var request = new UpdateAccountRequest(account.Id, account.FamilyId, "Hijacked", AccountType.Savings, "EUR", 1m);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());

        var result = await handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error!.Type.ShouldBe(ErrorType.NotFound);
        context.ChangeTracker.Clear();
        (await context.Accounts.SingleAsync(a => a.Id == account.Id)).Name.ShouldBe("Their Name");
    }
}
