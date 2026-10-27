using AfinApp.ApiService.Helpers;
using AfinApp.Data.Shared;
using Microsoft.AspNetCore.Http;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Helpers;

public class ApiResultHelperTests
{
    [Fact]
    public void ToResult_WhenResultIsSuccessWithData_ReturnsIResult()
    {
        var data = new { Id = Guid.NewGuid(), Name = "Checking" };
        var successResult = Result.Success(data);

        var httpResult = successResult.ToResult();

        httpResult.ShouldNotBeNull();
        httpResult.ShouldBeAssignableTo<IResult>();
    }

    [Fact]
    public void ToResult_WhenResultIsSuccessWithoutData_ReturnsIResult()
    {
        var successResult = Result.Success();

        var httpResult = successResult.ToResult();

        httpResult.ShouldNotBeNull();
        httpResult.ShouldBeAssignableTo<IResult>();
    }

    [Fact]
    public void ToResult_WhenResultIsFailure_ReturnsIResult()
    {
        var error = new Error(ErrorType.NotFound, "Account.NotFound", "The account was not found.");
        var failureResult = Result.Failure(error);

        var httpResult = failureResult.ToResult();

        httpResult.ShouldNotBeNull();
        httpResult.ShouldBeAssignableTo<IResult>();
    }

    [Fact]
    public void ToResult_WhenResultIsValidationFailure_ReturnsIResult()
    {
        var error = new Error(ErrorType.Validation, "Account.InvalidName", "The account name cannot be empty.");
        var failureResult = Result.Failure(error);

        var httpResult = failureResult.ToResult();

        httpResult.ShouldNotBeNull();
        httpResult.ShouldBeAssignableTo<IResult>();
    }
}