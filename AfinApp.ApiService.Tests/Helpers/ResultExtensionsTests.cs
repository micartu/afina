using AfinApp.ApiService.Helpers;
using AfinApp.Data.Shared;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.DependencyInjection;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Helpers;

public class ResultExtensionsTests
{
    private static async Task<int> ExecuteAndGetStatusCode(IResult result)
    {
        var context = new DefaultHttpContext
        {
            RequestServices = new ServiceCollection().AddOptions().AddLogging().BuildServiceProvider()
        };
        context.Response.Body = new MemoryStream();

        await result.ExecuteAsync(context);

        return context.Response.StatusCode;
    }

    [Fact]
    public async Task ToResult_WhenResultIsSuccessWithData_ReturnsOkWithData()
    {
        var data = new { Id = Guid.NewGuid(), Name = "Checking" };
        var successResult = Result.Success(data);

        var httpResult = successResult.ToResult();

        httpResult.ShouldNotBeNull();
        (await ExecuteAndGetStatusCode(httpResult)).ShouldBe(StatusCodes.Status200OK);
    }

    [Fact]
    public async Task ToResult_WhenResultIsSuccessWithoutData_ReturnsNoContent()
    {
        var successResult = Result.Success();

        var httpResult = successResult.ToResult();

        httpResult.ShouldNotBeNull();
        (await ExecuteAndGetStatusCode(httpResult)).ShouldBe(StatusCodes.Status204NoContent);
    }

    [Fact]
    public async Task ToResult_WhenResultIsNotFoundFailure_ReturnsNotFound()
    {
        var error = new Error(ErrorType.NotFound, "Account.NotFound", "The account was not found.");
        var failureResult = Result.Failure(error);

        var httpResult = failureResult.ToResult();

        httpResult.ShouldNotBeNull();
        (await ExecuteAndGetStatusCode(httpResult)).ShouldBe(StatusCodes.Status404NotFound);
    }

    [Fact]
    public async Task ToResult_WhenResultIsValidationFailure_ReturnsBadRequest()
    {
        var error = new Error(ErrorType.Validation, "Account.InvalidName", "The account name cannot be empty.");
        var failureResult = Result.Failure(error);

        var httpResult = failureResult.ToResult();

        httpResult.ShouldNotBeNull();
        (await ExecuteAndGetStatusCode(httpResult)).ShouldBe(StatusCodes.Status400BadRequest);
    }
}
