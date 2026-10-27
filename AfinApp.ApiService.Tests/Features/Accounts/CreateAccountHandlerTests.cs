using AfinApp.ApiService.Features.Accounts;
using AfinApp.ApiService.Features.Accounts.Requests;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using FluentValidation;
using FluentValidation.Results;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Accounts;

public class CreateAccountHandlerTests
{
    private readonly IAccountRelevantContext _context = Substitute.For<IAccountRelevantContext>();
    private readonly IValidator<IAccountRequest> _validator = Substitute.For<IValidator<IAccountRequest>>();
    private readonly CreateAccountHandler _handler;

    public CreateAccountHandlerTests()
    {
        _handler = new CreateAccountHandler(_context, _validator);
    }

    [Fact]
    public async Task Handle_WhenValidationFails_ReturnsFailureWithoutSaving()
    {
        var request = new CreateAccountRequest(Guid.NewGuid(), "", AccountType.Checking, "USD", 0m);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult([new ValidationFailure("Name", "Name is required")]));

        var result = await _handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Validation.Failed");
        await _context.DidNotReceive().SaveChangesAsync(Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Handle_WhenValid_AddsAccountAndSaves()
    {
        var request = new CreateAccountRequest(Guid.NewGuid(), "Savings", AccountType.Savings, "USD", 100m);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());

        _context.SaveChangesAsync(Arg.Any<CancellationToken>())
            .Returns(Task.FromResult(1));

        var result = await _handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.Name.ShouldBe("Savings");
        result.Value.Currency.ShouldBe("USD");
        await _context.Received(1).SaveChangesAsync(Arg.Any<CancellationToken>());
    }
}