using AfinApp.ApiService.Features.AssetPrices;
using AfinApp.ApiService.Features.AssetPrices.Requests;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Entities;
using AfinApp.Data.Shared;
using Mediator;
using Microsoft.AspNetCore.Http;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Modules;

public class AssetPriceModuleTests
{
    private readonly IMediator _mediator = Substitute.For<IMediator>();

    private static AssetPriceResponse Response() => new AssetPrice
    {
        Id = Guid.NewGuid(),
        AssetId = Guid.NewGuid(),
        Date = new DateTime(2024, 5, 1, 0, 0, 0, DateTimeKind.Utc),
        ClosePrice = 189.5m
    }.ConvertToResponse();

    [Fact]
    public async Task GetAll_ReturnsOk()
    {
        _mediator.Send(Arg.Any<GetAllAssetPricesRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<IEnumerable<AssetPriceResponse>>([Response()]));

        var http = await AssetPriceModule.GetAll(_mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status200OK);
    }

    [Fact]
    public async Task GetById_WhenSuccess_ReturnsOk()
    {
        var expected = Response();
        _mediator.Send(Arg.Any<GetAssetPriceByIdRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<AssetPriceResponse>>(expected));

        var http = await AssetPriceModule.GetById(expected.Id, _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status200OK);
        await _mediator.Received(1).Send(
            Arg.Is<GetAssetPriceByIdRequest>(r => r.Id == expected.Id),
            Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task GetById_WhenNotFound_ReturnsNotFound()
    {
        _mediator.Send(Arg.Any<GetAssetPriceByIdRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<AssetPriceResponse>>(
                new Error(ErrorType.NotFound, "AssetPrice.NotFound", "Not found")));

        var http = await AssetPriceModule.GetById(Guid.NewGuid(), _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status404NotFound);
    }

    [Fact]
    public async Task Create_WhenSuccess_ReturnsCreated()
    {
        _mediator.Send(Arg.Any<CreateAssetPriceRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<AssetPriceResponse>>(Response()));

        var http = await AssetPriceModule.Create(
            new CreateAssetPriceRequest(Guid.NewGuid(), DateTime.UtcNow, 189.5m),
            _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status201Created);
    }

    [Fact]
    public async Task Create_WhenValidationFails_ReturnsBadRequest()
    {
        _mediator.Send(Arg.Any<CreateAssetPriceRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<AssetPriceResponse>>(
                new Error(ErrorType.Validation, "Validation.Failed", "Validation failed")));

        var http = await AssetPriceModule.Create(
            new CreateAssetPriceRequest(Guid.NewGuid(), DateTime.UtcNow, 0m),
            _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status400BadRequest);
    }

    [Fact]
    public async Task Update_WhenSuccess_AppliesRouteIdAndReturnsOk()
    {
        var id = Guid.NewGuid();
        _mediator.Send(Arg.Any<UpdateAssetPriceRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<AssetPriceResponse>>(Response()));

        var http = await AssetPriceModule.Update(
            id,
            new UpdateAssetPriceRequest(Guid.NewGuid(), Guid.NewGuid(), DateTime.UtcNow, 200m),
            _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status200OK);
        await _mediator.Received(1).Send(
            Arg.Is<UpdateAssetPriceRequest>(r => r.Id == id),
            Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Update_WhenNotFound_ReturnsNotFound()
    {
        _mediator.Send(Arg.Any<UpdateAssetPriceRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<AssetPriceResponse>>(
                new Error(ErrorType.NotFound, "AssetPrice.NotFound", "Not found")));

        var http = await AssetPriceModule.Update(
            Guid.NewGuid(),
            new UpdateAssetPriceRequest(Guid.NewGuid(), Guid.NewGuid(), DateTime.UtcNow, 200m),
            _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status404NotFound);
    }

    [Fact]
    public async Task Delete_WhenSuccess_ReturnsNoContent()
    {
        var id = Guid.NewGuid();
        _mediator.Send(Arg.Any<DeleteAssetPriceRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult(Result.Success()));

        var http = await AssetPriceModule.Delete(id, _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status204NoContent);
        await _mediator.Received(1).Send(
            Arg.Is<DeleteAssetPriceRequest>(r => r.Id == id),
            Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Delete_WhenNotFound_ReturnsNotFound()
    {
        _mediator.Send(Arg.Any<DeleteAssetPriceRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult(
                Result.Failure(new Error(ErrorType.NotFound, "AssetPrice.NotFound", "Not found"))));

        var http = await AssetPriceModule.Delete(Guid.NewGuid(), _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status404NotFound);
    }
}
