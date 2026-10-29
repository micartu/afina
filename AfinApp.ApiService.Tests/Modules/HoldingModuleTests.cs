using AfinApp.ApiService.Features.Holdings;
using AfinApp.ApiService.Features.Holdings.Requests;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Entities;
using AfinApp.Data.Shared;
using Mediator;
using Microsoft.AspNetCore.Http;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Modules;

public class HoldingModuleTests
{
    private readonly IMediator _mediator = Substitute.For<IMediator>();

    private static HoldingResponse Response() => new Holding
    {
        Id = Guid.NewGuid(),
        AccountId = Guid.NewGuid(),
        AssetId = Guid.NewGuid(),
        Quantity = 10m,
        AverageCostBasis = 150m
    }.ConvertToResponse();

    [Fact]
    public async Task GetAll_ReturnsOk()
    {
        _mediator.Send(Arg.Any<GetAllHoldingsRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<IEnumerable<HoldingResponse>>([Response()]));

        var http = await HoldingModule.GetAll(_mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status200OK);
    }

    [Fact]
    public async Task GetById_WhenSuccess_ReturnsOk()
    {
        var expected = Response();
        _mediator.Send(Arg.Any<GetHoldingByIdRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<HoldingResponse>>(expected));

        var http = await HoldingModule.GetById(expected.Id, _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status200OK);
        await _mediator.Received(1).Send(
            Arg.Is<GetHoldingByIdRequest>(r => r.Id == expected.Id),
            Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task GetById_WhenNotFound_ReturnsNotFound()
    {
        _mediator.Send(Arg.Any<GetHoldingByIdRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<HoldingResponse>>(
                new Error(ErrorType.NotFound, "Holding.NotFound", "Not found")));

        var http = await HoldingModule.GetById(Guid.NewGuid(), _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status404NotFound);
    }

    [Fact]
    public async Task Create_WhenSuccess_ReturnsCreated()
    {
        _mediator.Send(Arg.Any<CreateHoldingRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<HoldingResponse>>(Response()));

        var http = await HoldingModule.Create(
            new CreateHoldingRequest(Guid.NewGuid(), Guid.NewGuid(), 10m, 150m),
            _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status201Created);
    }

    [Fact]
    public async Task Create_WhenValidationFails_ReturnsBadRequest()
    {
        _mediator.Send(Arg.Any<CreateHoldingRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<HoldingResponse>>(
                new Error(ErrorType.Validation, "Validation.Failed", "Validation failed")));

        var http = await HoldingModule.Create(
            new CreateHoldingRequest(Guid.NewGuid(), Guid.NewGuid(), 0m, 150m),
            _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status400BadRequest);
    }

    [Fact]
    public async Task Update_WhenSuccess_AppliesRouteIdAndReturnsOk()
    {
        var id = Guid.NewGuid();
        _mediator.Send(Arg.Any<UpdateHoldingRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<HoldingResponse>>(Response()));

        var http = await HoldingModule.Update(
            id,
            new UpdateHoldingRequest(Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), 20m, 160m),
            _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status200OK);
        await _mediator.Received(1).Send(
            Arg.Is<UpdateHoldingRequest>(r => r.Id == id && r.Quantity == 20m),
            Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Update_WhenNotFound_ReturnsNotFound()
    {
        _mediator.Send(Arg.Any<UpdateHoldingRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<HoldingResponse>>(
                new Error(ErrorType.NotFound, "Holding.NotFound", "Not found")));

        var http = await HoldingModule.Update(
            Guid.NewGuid(),
            new UpdateHoldingRequest(Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), 20m, 160m),
            _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status404NotFound);
    }

    [Fact]
    public async Task Delete_WhenSuccess_ReturnsNoContent()
    {
        var id = Guid.NewGuid();
        _mediator.Send(Arg.Any<DeleteHoldingRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult(Result.Success()));

        var http = await HoldingModule.Delete(id, _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status204NoContent);
        await _mediator.Received(1).Send(
            Arg.Is<DeleteHoldingRequest>(r => r.Id == id),
            Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Delete_WhenNotFound_ReturnsNotFound()
    {
        _mediator.Send(Arg.Any<DeleteHoldingRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult(
                Result.Failure(new Error(ErrorType.NotFound, "Holding.NotFound", "Not found"))));

        var http = await HoldingModule.Delete(Guid.NewGuid(), _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status404NotFound);
    }
}
