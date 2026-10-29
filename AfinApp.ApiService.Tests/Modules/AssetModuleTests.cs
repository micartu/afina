using AfinApp.ApiService.Features.Assets;
using AfinApp.ApiService.Features.Assets.Requests;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Entities;
using AfinApp.Data.Shared;
using Mediator;
using Microsoft.AspNetCore.Http;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Modules;

public class AssetModuleTests
{
    private readonly IMediator _mediator = Substitute.For<IMediator>();

    private static AssetResponse Response() => new Asset
    {
        Id = Guid.NewGuid(),
        Ticker = "AAPL",
        Name = "Apple Inc.",
        AssetType = AssetType.Stock
    }.ConvertToResponse();

    [Fact]
    public async Task GetAll_ReturnsOk()
    {
        _mediator.Send(Arg.Any<GetAllAssetsRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<IEnumerable<AssetResponse>>([Response()]));

        var http = await AssetModule.GetAll(_mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status200OK);
    }

    [Fact]
    public async Task GetById_WhenSuccess_ReturnsOk()
    {
        var expected = Response();
        _mediator.Send(Arg.Any<GetAssetByIdRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<AssetResponse>>(expected));

        var http = await AssetModule.GetById(expected.Id, _mediator);

        var snapshot = await http.ShouldHaveStatusCode(StatusCodes.Status200OK);
        snapshot.Body.ShouldContain(expected.Ticker);
        await _mediator.Received(1).Send(
            Arg.Is<GetAssetByIdRequest>(r => r.Id == expected.Id),
            Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task GetById_WhenNotFound_ReturnsNotFound()
    {
        _mediator.Send(Arg.Any<GetAssetByIdRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<AssetResponse>>(
                new Error(ErrorType.NotFound, "Asset.NotFound", "Not found")));

        var http = await AssetModule.GetById(Guid.NewGuid(), _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status404NotFound);
    }

    [Fact]
    public async Task Create_WhenSuccess_ReturnsCreated()
    {
        _mediator.Send(Arg.Any<CreateAssetRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<AssetResponse>>(Response()));

        var http = await AssetModule.Create(new CreateAssetRequest("AAPL", "Apple Inc.", AssetType.Stock), _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status201Created);
    }

    [Fact]
    public async Task Create_WhenValidationFails_ReturnsBadRequest()
    {
        _mediator.Send(Arg.Any<CreateAssetRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<AssetResponse>>(
                new Error(ErrorType.Validation, "Validation.Failed", "Validation failed")));

        var http = await AssetModule.Create(new CreateAssetRequest("", "", AssetType.Stock), _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status400BadRequest);
    }

    [Fact]
    public async Task Update_WhenSuccess_AppliesRouteIdAndReturnsOk()
    {
        var id = Guid.NewGuid();
        _mediator.Send(Arg.Any<UpdateAssetRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<AssetResponse>>(Response()));

        var http = await AssetModule.Update(
            id,
            new UpdateAssetRequest(Guid.NewGuid(), "MSFT", "Microsoft", AssetType.Stock),
            _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status200OK);
        await _mediator.Received(1).Send(
            Arg.Is<UpdateAssetRequest>(r => r.Id == id && r.Ticker == "MSFT"),
            Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Update_WhenNotFound_ReturnsNotFound()
    {
        _mediator.Send(Arg.Any<UpdateAssetRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<AssetResponse>>(
                new Error(ErrorType.NotFound, "Asset.NotFound", "Not found")));

        var http = await AssetModule.Update(
            Guid.NewGuid(),
            new UpdateAssetRequest(Guid.NewGuid(), "MSFT", "Microsoft", AssetType.Stock),
            _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status404NotFound);
    }

    [Fact]
    public async Task Delete_WhenSuccess_ReturnsNoContent()
    {
        var id = Guid.NewGuid();
        _mediator.Send(Arg.Any<DeleteAssetRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult(Result.Success()));

        var http = await AssetModule.Delete(id, _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status204NoContent);
        await _mediator.Received(1).Send(
            Arg.Is<DeleteAssetRequest>(r => r.Id == id),
            Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Delete_WhenNotFound_ReturnsNotFound()
    {
        _mediator.Send(Arg.Any<DeleteAssetRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult(Result.Failure(new Error(ErrorType.NotFound, "Asset.NotFound", "Not found"))));

        var http = await AssetModule.Delete(Guid.NewGuid(), _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status404NotFound);
    }
}
