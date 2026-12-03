using Carter;
using Mediator;
using AfinApp.Data.Shared;
using AfinApp.ApiService.Helpers;
using AfinApp.ApiService.Features.Data.Requests;

namespace AfinApp.ApiService.Features.Data;

/// <summary>
/// The "delete all my records" endpoint of the clients (Settings → delete data).
///
/// It lives apart from the per-record modules because it is not about one record: it wipes the
/// whole account of the caller and is therefore only reachable with an explicit <c>DELETE</c>.
/// </summary>
public class DataModule : ICarterModule
{
    public void AddRoutes(IEndpointRouteBuilder app)
    {
        var end = app.MapGroup(Const.apiData).RequireAuthorization();
        end.MapDelete("", DeleteAll);
    }

    public static async Task<IResult> DeleteAll(IMediator m)
    {
        var r = await m.Send(new DeleteAllDataRequest());
        if (r.IsSuccess)
            return Results.Ok(r.Value);

        // Wiping an account without an identified owner is not a server fault: the caller has
        // to sign in again. (The shared helper maps Unauthorized to 500, which is not what a
        // client of a destructive endpoint should be told.)
        if (r.Error is { Type: ErrorType.Unauthorized })
            return Results.Problem(
                detail: r.Error.Description,
                statusCode: StatusCodes.Status401Unauthorized);

        return ApiResultHelper.HandleError(r.Error, "Error");
    }
}
