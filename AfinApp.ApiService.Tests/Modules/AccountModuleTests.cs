using AfinApp.ApiService.Features.Accounts;
using AfinApp.ApiService.Features.Accounts.Requests;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Entities;
using AfinApp.Data.Shared;
using Mediator;
using Microsoft.AspNetCore.Http;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Modules;

/// <summary>
/// Exercises the Carter endpoints declared in <see cref="AccountModule"/>, asserting on the HTTP
/// result each endpoint returns for both successful and failed mediator outcomes.
/// </summary>
public class AccountModuleTests
{
    private readonly IMediator _mediator = Substitute.For<IMediator>();
    private readonly AccountModule _module = new();

    private static AccountResponse Response() => new Account
    {
        Id = Guid.NewGuid(),
        FamilyId = Guid.NewGuid(),
        Name = "Checking",
        Type = AccountType.Checking,
        Currency = "USD",
        InitialBalance = 10m
    }.ConvertToResponse();

    [Fact]
    public async Task GetAll_ReturnsOk()
    {
        var items = new[] { Response() };
        _mediator.Send(Arg.Any<GetAllAccountsRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<IEnumerable<AccountResponse>>(items));

        var http = await AccountModule.GetAll(_mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status200OK);
        await _mediator.Received(1).Send(Arg.Any<GetAllAccountsRequest>(), Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task GetById_WhenSuccess_ReturnsOk()
    {
        var expected = Response();
        _mediator.Send(Arg.Any<GetAccountByIdRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<AccountResponse>>(expected));

        var http = await AccountModule.GetById(expected.Id, _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status200OK);
        await _mediator.Received(1).Send(
            Arg.Is<GetAccountByIdRequest>(r => r.Id == expected.Id),
            Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task GetById_WhenNotFound_ReturnsNotFound()
    {
        _mediator.Send(Arg.Any<GetAccountByIdRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<AccountResponse>>(
                new Error(ErrorType.NotFound, "Account.NotFound", "Not found")));

        var http = await AccountModule.GetById(Guid.NewGuid(), _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status404NotFound);
    }

    [Fact]
    public async Task Create_WhenSuccess_ReturnsCreated()
    {
        var request = new CreateAccountRequest(Guid.NewGuid(), "Checking", AccountType.Checking, "USD", 10m);
        _mediator.Send(Arg.Any<CreateAccountRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<AccountResponse>>(Response()));

        var http = await AccountModule.Create(request, _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status201Created);
        await _mediator.Received(1).Send(
            Arg.Is<CreateAccountRequest>(r => r.Name == request.Name),
            Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Create_WhenValidationFails_ReturnsBadRequest()
    {
        _mediator.Send(Arg.Any<CreateAccountRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<AccountResponse>>(
                new Error(ErrorType.Validation, "Validation.Failed", "Validation failed")));

        var http = await AccountModule.Create(
            new CreateAccountRequest(Guid.NewGuid(), string.Empty, AccountType.Checking, "USD", 0m),
            _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status400BadRequest);
    }

    [Fact]
    public async Task Update_WhenSuccess_AppliesRouteIdAndReturnsOk()
    {
        var id = Guid.NewGuid();
        _mediator.Send(Arg.Any<UpdateAccountRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<AccountResponse>>(Response()));

        var http = await AccountModule.Update(
            id,
            new UpdateAccountRequest(Guid.NewGuid(), Guid.NewGuid(), "Renamed", AccountType.Savings, "EUR", 5m),
            _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status200OK);
        await _mediator.Received(1).Send(
            Arg.Is<UpdateAccountRequest>(r => r.Id == id && r.Name == "Renamed"),
            Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Update_WhenNotFound_ReturnsNotFound()
    {
        _mediator.Send(Arg.Any<UpdateAccountRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<AccountResponse>>(
                new Error(ErrorType.NotFound, "Account.NotFound", "Not found")));

        var http = await AccountModule.Update(
            Guid.NewGuid(),
            new UpdateAccountRequest(Guid.NewGuid(), Guid.NewGuid(), "x", AccountType.Checking, "USD", 1m),
            _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status404NotFound);
    }

    [Fact]
    public async Task Delete_WhenSuccess_ReturnsNoContent()
    {
        var id = Guid.NewGuid();
        _mediator.Send(Arg.Any<DeleteAccountRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult(Result.Success()));

        var http = await AccountModule.Delete(id, _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status204NoContent);
        await _mediator.Received(1).Send(
            Arg.Is<DeleteAccountRequest>(r => r.Id == id),
            Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Delete_WhenNotFound_ReturnsNotFound()
    {
        _mediator.Send(Arg.Any<DeleteAccountRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult(Result.Failure(new Error(ErrorType.NotFound, "Account.NotFound", "Not found"))));

        var http = await AccountModule.Delete(Guid.NewGuid(), _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status404NotFound);
    }
}
