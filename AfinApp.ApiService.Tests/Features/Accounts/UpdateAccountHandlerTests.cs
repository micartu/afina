using AfinApp.ApiService.Features.Accounts;
using AfinApp.ApiService.Features.Accounts.Requests;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using AfinApp.Data.Shared;
using FluentValidation;
using FluentValidation.Results;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Accounts;

public class UpdateAccountHandlerTests
{
    private readonly IAccountRelevantContext _context = Substitute.For<IAccountRelevantContext>();
    private readonly IValidator<IAccountRequest> _validator = Substitute.For<IValidator<IAccountRequest>>();
    private readonly UpdateAccountHandler _handler;

    public UpdateAccountHandlerTests()
    {
        _handler = new UpdateAccountHandler(_context, _validator);
    }

    [Fact]
    public async Task Handle_WhenValidationFails_ReturnsFailureWithoutSaving()
    {
        var request = new UpdateAccountRequest(Guid.NewGuid(), Guid.NewGuid(), "", AccountType.Checking, "USD", 0m);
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
    public async Task Handle_WhenAccountNotFound_ReturnsNotFoundError()
    {
        var request = new UpdateAccountRequest(Guid.NewGuid(), Guid.NewGuid(), "Savings", AccountType.Savings, "USD", 100m);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());
        _context.Accounts.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Account?>((Account?)null));

        var result = await _handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Type.ShouldBe(ErrorType.NotFound);
        result.Error.Code.ShouldBe("Account.NotFound");
        await _context.DidNotReceive().SaveChangesAsync(Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Handle_WhenAccountExists_UpdatesPropertiesAndSaves()
    {
        var account = new Account
        {
            Id = Guid.NewGuid(),
            FamilyId = Guid.NewGuid(),
            Name = "Old Name",
            Type = AccountType.Checking,
            Currency = "USD",
            InitialBalance = 0m
        };
        var request = new UpdateAccountRequest(account.Id, Guid.NewGuid(), "New Name", AccountType.Savings, "EUR", 500m);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());
        _context.Accounts.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Account?>(account));
        _context.SaveChangesAsync(Arg.Any<CancellationToken>())
            .Returns(Task.FromResult(1));

        var result = await _handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.Id.ShouldBe(account.Id);
        result.Value.FamilyId.ShouldBe(request.FamilyId);
        result.Value.Name.ShouldBe("New Name");
        result.Value.Type.ShouldBe(AccountType.Savings);
        result.Value.Currency.ShouldBe("EUR");
        result.Value.InitialBalance.ShouldBe(500m);
        await _context.Received(1).SaveChangesAsync(Arg.Any<CancellationToken>());
    }
}
