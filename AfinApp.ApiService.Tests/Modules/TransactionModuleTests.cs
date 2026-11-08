using AfinApp.ApiService.Features.Transactions;
using AfinApp.ApiService.Features.Transactions.Requests;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Entities;
using AfinApp.Data.Shared;
using Mediator;
using Microsoft.AspNetCore.Http;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Modules;

public class TransactionModuleTests
{
    private readonly IMediator _mediator = Substitute.For<IMediator>();

    private static TransactionResponse Response() => new Transaction
    {
        Id = Guid.NewGuid(),
        AccountId = Guid.NewGuid(),
        CategoryId = Guid.NewGuid(),
        Amount = 42m,
        Date = new DateTime(2024, 5, 1, 0, 0, 0, DateTimeKind.Utc),
        Description = "Groceries",
        Type = TransactionType.Expense,
        TargetAccountId = null
    }.ConvertToResponse();

    [Fact]
    public async Task GetAll_ReturnsOk()
    {
        _mediator.Send(Arg.Any<GetAllTransactionsRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<IEnumerable<TransactionResponse>>([Response()]));

        var http = await TransactionModule.GetAll(_mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status200OK);
    }

    [Fact]
    public async Task GetById_WhenSuccess_ReturnsOk()
    {
        var expected = Response();
        _mediator.Send(Arg.Any<GetTransactionByIdRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<TransactionResponse>>(expected));

        var http = await TransactionModule.GetById(expected.Id, _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status200OK);
        await _mediator.Received(1).Send(
            Arg.Is<GetTransactionByIdRequest>(r => r.Id == expected.Id),
            Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task GetById_WhenNotFound_ReturnsNotFound()
    {
        _mediator.Send(Arg.Any<GetTransactionByIdRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<TransactionResponse>>(
                new Error(ErrorType.NotFound, "Transaction.NotFound", "Not found")));

        var http = await TransactionModule.GetById(Guid.NewGuid(), _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status404NotFound);
    }

    [Fact]
    public async Task Create_WhenSuccess_ReturnsCreated()
    {
        _mediator.Send(Arg.Any<CreateTransactionRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<TransactionResponse>>(Response()));

        var http = await TransactionModule.Create(
                new CreateTransactionRequest(Guid.NewGuid(), null, null, 42m, DateTime.UtcNow, "Groceries", TransactionType.Expense, null),
                _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status201Created);
    }

    [Fact]
    public async Task Create_WhenValidationFails_ReturnsBadRequest()
    {
        _mediator.Send(Arg.Any<CreateTransactionRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<TransactionResponse>>(
                new Error(ErrorType.Validation, "Validation.Failed", "Validation failed")));

        var http = await TransactionModule.Create(
            new CreateTransactionRequest(Guid.NewGuid(), null, null, 0m, DateTime.UtcNow, "", TransactionType.Expense, null),
            _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status400BadRequest);
    }

    [Fact]
    public async Task Update_WhenSuccess_AppliesRouteIdAndReturnsOk()
    {
        var id = Guid.NewGuid();
        _mediator.Send(Arg.Any<UpdateTransactionRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<TransactionResponse>>(Response()));

        var http = await TransactionModule.Update(
            id,
            new UpdateTransactionRequest(
                Guid.NewGuid(),
                Guid.NewGuid(),
                Guid.NewGuid(),
                Guid.NewGuid(),
                99m,
                DateTime.UtcNow,
                "Updated",
                TransactionType.Income,
                Guid.NewGuid()),
            _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status200OK);
        await _mediator.Received(1).Send(
            Arg.Is<UpdateTransactionRequest>(r => r.Id == id && r.Amount == 99m && r.Description == "Updated"),
            Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Update_WhenNotFound_ReturnsNotFound()
    {
        _mediator.Send(Arg.Any<UpdateTransactionRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<TransactionResponse>>(
                new Error(ErrorType.NotFound, "Transaction.NotFound", "Not found")));

        var http = await TransactionModule.Update(
            Guid.NewGuid(),
            new UpdateTransactionRequest(
                Guid.NewGuid(),
                Guid.NewGuid(),
                Guid.NewGuid(),
                null,
                99m,
                DateTime.UtcNow,
                "Updated",
                TransactionType.Income,
                null),
            _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status404NotFound);
    }

    [Fact]
    public async Task Delete_WhenSuccess_ReturnsNoContent()
    {
        var id = Guid.NewGuid();
        _mediator.Send(Arg.Any<DeleteTransactionRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult(Result.Success()));

        var http = await TransactionModule.Delete(id, _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status204NoContent);
        await _mediator.Received(1).Send(
            Arg.Is<DeleteTransactionRequest>(r => r.Id == id),
            Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Delete_WhenNotFound_ReturnsNotFound()
    {
        _mediator.Send(Arg.Any<DeleteTransactionRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult(
                Result.Failure(new Error(ErrorType.NotFound, "Transaction.NotFound", "Not found"))));

        var http = await TransactionModule.Delete(Guid.NewGuid(), _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status404NotFound);
    }
}