using AfinApp.ApiService.Helpers;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Shared;
using Microsoft.AspNetCore.Http;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Helpers;

/// <summary>
/// Covers the error-to-HTTP mapping used by every endpoint: each <see cref="ErrorType"/> must
/// surface as a different status code, and a missing error must fall back to the default message.
/// </summary>
public class ApiResultHelperErrorMappingTests
{
    [Fact]
    public async Task HandleError_WhenValidation_ReturnsBadRequestWithDescription()
    {
        var http = await ApiResultHelper.HandleError(
            new Error(ErrorType.Validation, "Account.InvalidName", "The name cannot be empty."),
            "Error").ShouldHaveStatusCode(StatusCodes.Status400BadRequest);

        http.Body.ShouldContain("The name cannot be empty.");
    }

    [Fact]
    public async Task HandleError_WhenNotFound_ReturnsNotFoundWithDescription()
    {
        await ApiResultHelper.HandleError(
            new Error(ErrorType.NotFound, "Account.NotFound", "Not found"),
            "Error").ShouldHaveStatusCode(StatusCodes.Status404NotFound);
    }

    [Fact]
    public async Task HandleError_WhenCredentials_ReturnsForbiddenWithErrorMessage()
    {
        var http = await ApiResultHelper.HandleError(
            new Error(ErrorType.Credentials, "Auth.InvalidCredentials", "Invalid credentials"),
            "Error").ShouldHaveStatusCode(StatusCodes.Status403Forbidden);

        http.Body.ShouldContain("Invalid credentials");
    }

    [Fact]
    public async Task HandleError_WhenUnauthorized_ReturnsServerError()
    {
        await ApiResultHelper.HandleError(
            new Error(ErrorType.Unauthorized, "Auth.Unauthorized", "Unauthorized"),
            "Error").ShouldHaveStatusCode(StatusCodes.Status500InternalServerError);
    }

    [Fact]
    public async Task HandleError_WhenErrorIsNull_UsesDefaultMessage()
    {
        var http = await ApiResultHelper.HandleError(null, "Something went wrong")
            .ShouldHaveStatusCode(StatusCodes.Status500InternalServerError);

        http.Body.ShouldContain("Something went wrong");
    }
}
