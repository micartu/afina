using Carter;
using Mediator;
using AfinApp.Data.Shared;
using AfinApp.ApiService.Helpers;
using AfinApp.ApiService.Features.Holdings.Requests;

namespace AfinApp.ApiService.Features.Holdings;

public class HoldingModule : ICarterModule
{
    public void AddRoutes(IEndpointRouteBuilder app)
    {
        var end = app.MapGroup(Const.apiHoldings).RequireAuthorization();
        end.MapGet("", GetAll);
        end.MapGet("{id}", GetById);
        end.MapPost("", Create);
        end.MapPut("{id}", Update);
        end.MapDelete("{id}", Delete);
    }

    public static async Task<IResult> GetAll(IMediator m) =>
        Results.Ok(await m.Send(new GetAllHoldingsRequest()));

    public static async Task<IResult> GetById(Guid id, IMediator m)
    {
        var r = await m.Send(new GetHoldingByIdRequest(id));
        return r.IsSuccess
            ? Results.Ok(r.Value)
            : ApiResultHelper.HandleError(r.Error, "Error");
    }

    public static async Task<IResult> Create(CreateHoldingRequest req, IMediator m)
    {
        var r = await m.Send(req);
        return r.IsSuccess
            ? Results.Created($"{Const.apiHoldings}/{r.Value!.Id}", r.Value)
            : ApiResultHelper.HandleError(r.Error, "Error");
    }

    public static async Task<IResult> Update(Guid id, UpdateHoldingRequest req, IMediator m)
    {
        var r = await m.Send(req with { Id = id });
        return r.IsSuccess
            ? Results.Ok(r.Value)
            : ApiResultHelper.HandleError(r.Error, "Error");
    }

    public static async Task<IResult> Delete(Guid id, IMediator m)
    {
        var r = await m.Send(new DeleteHoldingRequest(id));
        return r.IsSuccess
            ? Results.NoContent()
            : ApiResultHelper.HandleError(r.Error, "Error");
    }
}
