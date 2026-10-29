using AfinApp.ApiService.Features.Families;
using AfinApp.ApiService.Features.Families.Requests;
using AfinApp.Data.Context;
using FluentValidation;
using FluentValidation.Results;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Families;

public class CreateFamilyHandlerTests
{
    private readonly IFamilyRelevantContext _context = Substitute.For<IFamilyRelevantContext>();
    private readonly IValidator<IFamilyRequest> _validator = Substitute.For<IValidator<IFamilyRequest>>();
    private readonly CreateFamilyHandler _handler;

    public CreateFamilyHandlerTests()
    {
        _handler = new CreateFamilyHandler(_context, _validator);
    }

    [Fact]
    public async Task Handle_WhenValidationFails_ReturnsFailureWithoutSaving()
    {
        var request = new CreateFamilyRequest(string.Empty);
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult([new ValidationFailure("Name", "Name is required")]));

        var result = await _handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Validation.Failed");
        await _context.DidNotReceive().SaveChangesAsync(Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Handle_ValidRequest_CreatesFamilySuccessfully()
    {
        var request = new CreateFamilyRequest("Smith Household");
        _validator.ValidateAsync(request, Arg.Any<CancellationToken>())
            .Returns(new ValidationResult());
        _context.SaveChangesAsync(Arg.Any<CancellationToken>()).Returns(Task.FromResult(1));

        var result = await _handler.Handle(request, CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.Name.ShouldBe("Smith Household");
        await _context.Received(1).SaveChangesAsync(Arg.Any<CancellationToken>());
    }
}