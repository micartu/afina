using AfinApp.Data.Shared;
using Microsoft.AspNetCore.Http;

namespace AfinApp.ApiService.Helpers;

public static class ResultExtensions
{
    public static IResult ToResult(this Result result) =>
        result.IsSuccess
            ? Results.NoContent()
            : ApiResultHelper.HandleError(result.Error, "Error");

    public static IResult ToResult<T>(this Result<T> result) =>
        result.IsSuccess
            ? Results.Ok(result.Value)
            : ApiResultHelper.HandleError(result.Error, "Error");
}
