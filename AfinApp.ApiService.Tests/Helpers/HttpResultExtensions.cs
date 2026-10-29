using System.Text.Json;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.DependencyInjection;
using Shouldly;

namespace AfinApp.ApiService.Tests.Helpers;

/// <summary>
/// Executes <see cref="IResult"/> values produced by the Carter endpoint handlers so tests can
/// assert on the real HTTP status code and payload instead of only on the result type.
/// </summary>
public static class HttpResultExtensions
{
    private static readonly JsonSerializerOptions JsonOptions = new(JsonSerializerDefaults.Web);

    public static async Task<HttpResultSnapshot> ExecuteAsync(this IResult result)
    {
        var context = new DefaultHttpContext
        {
            RequestServices = new ServiceCollection().AddOptions().AddLogging().BuildServiceProvider()
        };
        context.Request.Method = HttpMethods.Get;
        context.Response.Body = new MemoryStream();

        await result.ExecuteAsync(context);

        context.Response.Body.Seek(0, SeekOrigin.Begin);
        using var reader = new StreamReader(context.Response.Body, leaveOpen: true);
        var body = await reader.ReadToEndAsync();

        return new HttpResultSnapshot(context.Response.StatusCode, body);
    }

    public static async Task<HttpResultSnapshot> ShouldHaveStatusCode(this IResult result, int expectedStatusCode)
    {
        var snapshot = await result.ExecuteAsync();
        snapshot.StatusCode.ShouldBe(expectedStatusCode);
        return snapshot;
    }

    public static T Deserialize<T>(this HttpResultSnapshot snapshot) =>
        JsonSerializer.Deserialize<T>(snapshot.Body, JsonOptions)!;
}

public record HttpResultSnapshot(int StatusCode, string Body);
