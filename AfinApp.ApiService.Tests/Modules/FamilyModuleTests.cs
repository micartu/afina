using AfinApp.ApiService.Features.Families;
using AfinApp.ApiService.Features.Families.Requests;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Shared;
using Mediator;
using Microsoft.AspNetCore.Http;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Modules;

public class FamilyModuleTests
{
    private readonly IMediator _mediator = Substitute.For<IMediator>();

    private static FamilyResponse Response() => new(Guid.NewGuid(), "Smith Household", "kc-subject-of-the-caller");

    [Fact]
    public async Task GetAll_ReturnsOk()
    {
        _mediator.Send(Arg.Any<GetAllFamiliesRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<IEnumerable<FamilyResponse>>([Response()]));

        var http = await FamilyModule.GetAll(_mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status200OK);
    }

    [Fact]
    public async Task GetById_WhenSuccess_ReturnsOk()
    {
        var expected = Response();
        _mediator.Send(Arg.Any<GetFamilyByIdRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<FamilyResponse>>(expected));

        var http = await FamilyModule.GetById(expected.Id, _mediator);

        var snapshot = await http.ShouldHaveStatusCode(StatusCodes.Status200OK);
        snapshot.Body.ShouldContain(expected.Name);
    }

    [Fact]
    public async Task GetById_WhenNotFound_ReturnsNotFound()
    {
        _mediator.Send(Arg.Any<GetFamilyByIdRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<FamilyResponse>>(
                new Error(ErrorType.NotFound, "Family.NotFound", "Not found")));

        var http = await FamilyModule.GetById(Guid.NewGuid(), _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status404NotFound);
    }

    [Fact]
    public async Task Create_WhenSuccess_ReturnsCreated()
    {
        _mediator.Send(Arg.Any<CreateFamilyRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<FamilyResponse>>(Response()));

        var http = await FamilyModule.Create(new CreateFamilyRequest("Smith Household"), _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status201Created);
    }

    [Fact]
    public async Task Create_WhenValidationFails_ReturnsBadRequest()
    {
        _mediator.Send(Arg.Any<CreateFamilyRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<FamilyResponse>>(
                new Error(ErrorType.Validation, "Validation.Failed", "Validation failed")));

        var http = await FamilyModule.Create(new CreateFamilyRequest(""), _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status400BadRequest);
    }

    [Fact]
    public async Task Update_WhenSuccess_AppliesRouteIdAndReturnsOk()
    {
        var id = Guid.NewGuid();
        _mediator.Send(Arg.Any<UpdateFamilyRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<FamilyResponse>>(Response()));

        var http = await FamilyModule.Update(id, new UpdateFamilyRequest(Guid.NewGuid(), "Jones Household"), _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status200OK);
        await _mediator.Received(1).Send(
            Arg.Is<UpdateFamilyRequest>(r => r.Id == id && r.Name == "Jones Household"),
            Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Update_WhenNotFound_ReturnsNotFound()
    {
        _mediator.Send(Arg.Any<UpdateFamilyRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<FamilyResponse>>(
                new Error(ErrorType.NotFound, "Family.NotFound", "Not found")));

        var http = await FamilyModule.Update(Guid.NewGuid(), new UpdateFamilyRequest(Guid.NewGuid(), "Jones"), _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status404NotFound);
    }

    [Fact]
    public async Task Delete_WhenSuccess_ReturnsNoContent()
    {
        var id = Guid.NewGuid();
        _mediator.Send(Arg.Any<DeleteFamilyRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult(Result.Success()));

        var http = await FamilyModule.Delete(id, _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status204NoContent);
        await _mediator.Received(1).Send(
            Arg.Is<DeleteFamilyRequest>(r => r.Id == id),
            Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Delete_WhenNotFound_ReturnsNotFound()
    {
        _mediator.Send(Arg.Any<DeleteFamilyRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult(
                Result.Failure(new Error(ErrorType.NotFound, "Family.NotFound", "Not found"))));

        var http = await FamilyModule.Delete(Guid.NewGuid(), _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status404NotFound);
    }
}
