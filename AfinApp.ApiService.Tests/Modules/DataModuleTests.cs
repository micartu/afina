using AfinApp.ApiService.Features.Data;
using AfinApp.ApiService.Features.Data.Requests;
using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Shared;
using Mediator;
using Microsoft.AspNetCore.Http;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Modules;

/// <summary>
/// The "delete all my records" endpoint: it answers with the counters of the wipe and never
/// with a 204, so the clients can tell how much was removed.
/// </summary>
public class DataModuleTests
{
    private readonly IMediator _mediator = Substitute.For<IMediator>();

    private static DeleteAllDataResponse Response() => new(
        Transactions: 3,
        Holdings: 1,
        Accounts: 1,
        Categories: 2,
        Members: 2,
        Families: 1);

    [Fact]
    public async Task DeleteAll_WhenSuccess_ReturnsOkWithTheCounters()
    {
        _mediator.Send(Arg.Any<DeleteAllDataRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<DeleteAllDataResponse>>(Response()));

        var http = await DataModule.DeleteAll(_mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status200OK);
        await _mediator.Received(1).Send(Arg.Any<DeleteAllDataRequest>(), Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task DeleteAll_WithoutASignedInUser_ReturnsUnauthorized()
    {
        _mediator.Send(Arg.Any<DeleteAllDataRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<DeleteAllDataResponse>>(
                OwnershipExtensions.Anonymous()));

        var http = await DataModule.DeleteAll(_mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status401Unauthorized);
    }
}
