using AfinApp.ApiService.Features.Categories;
using AfinApp.ApiService.Features.Categories.Requests;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Entities;
using AfinApp.Data.Shared;
using Mediator;
using Microsoft.AspNetCore.Http;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Modules;

public class CategoryModuleTests
{
    private readonly IMediator _mediator = Substitute.For<IMediator>();

    private static CategoryResponse Response() => new Category
    {
        Id = Guid.NewGuid(),
        Name = "Groceries",
        Type = TransactionType.Expense,
        HexColor = "#FF0000"
    }.ConvertToResponse();

    [Fact]
    public async Task GetAll_ReturnsOk()
    {
        _mediator.Send(Arg.Any<GetAllCategoriesRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<IEnumerable<CategoryResponse>>([Response()]));

        var http = await CategoryModule.GetAll(_mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status200OK);
    }

    [Fact]
    public async Task GetById_WhenSuccess_ReturnsOk()
    {
        var expected = Response();
        _mediator.Send(Arg.Any<GetCategoryByIdRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<CategoryResponse>>(expected));

        var http = await CategoryModule.GetById(expected.Id, _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status200OK);
        await _mediator.Received(1).Send(
            Arg.Is<GetCategoryByIdRequest>(r => r.Id == expected.Id),
            Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task GetById_WhenNotFound_ReturnsNotFound()
    {
        _mediator.Send(Arg.Any<GetCategoryByIdRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<CategoryResponse>>(
                new Error(ErrorType.NotFound, "Category.NotFound", "Not found")));

        var http = await CategoryModule.GetById(Guid.NewGuid(), _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status404NotFound);
    }

    [Fact]
    public async Task Create_WhenSuccess_ReturnsCreated()
    {
        _mediator.Send(Arg.Any<CreateCategoryRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<CategoryResponse>>(Response()));

        var http = await CategoryModule.Create(
            new CreateCategoryRequest("Groceries", TransactionType.Expense, "#FF0000"),
            _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status201Created);
    }

    [Fact]
    public async Task Create_WhenValidationFails_ReturnsBadRequest()
    {
        _mediator.Send(Arg.Any<CreateCategoryRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<CategoryResponse>>(
                new Error(ErrorType.Validation, "Validation.Failed", "Validation failed")));

        var http = await CategoryModule.Create(
            new CreateCategoryRequest("", TransactionType.Expense, ""),
            _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status400BadRequest);
    }

    [Fact]
    public async Task Update_WhenSuccess_AppliesRouteIdAndReturnsOk()
    {
        var id = Guid.NewGuid();
        _mediator.Send(Arg.Any<UpdateCategoryRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<CategoryResponse>>(Response()));

        var http = await CategoryModule.Update(
            id,
            new UpdateCategoryRequest(Guid.NewGuid(), "Rent", TransactionType.Expense, "#00FF00"),
            _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status200OK);
        await _mediator.Received(1).Send(
            Arg.Is<UpdateCategoryRequest>(r => r.Id == id && r.Name == "Rent"),
            Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Update_WhenNotFound_ReturnsNotFound()
    {
        _mediator.Send(Arg.Any<UpdateCategoryRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult<Result<CategoryResponse>>(
                new Error(ErrorType.NotFound, "Category.NotFound", "Not found")));

        var http = await CategoryModule.Update(
            Guid.NewGuid(),
            new UpdateCategoryRequest(Guid.NewGuid(), "Rent", TransactionType.Expense, "#00FF00"),
            _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status404NotFound);
    }

    [Fact]
    public async Task Delete_WhenSuccess_ReturnsNoContent()
    {
        var id = Guid.NewGuid();
        _mediator.Send(Arg.Any<DeleteCategoryRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult(Result.Success()));

        var http = await CategoryModule.Delete(id, _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status204NoContent);
        await _mediator.Received(1).Send(
            Arg.Is<DeleteCategoryRequest>(r => r.Id == id),
            Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Delete_WhenNotFound_ReturnsNotFound()
    {
        _mediator.Send(Arg.Any<DeleteCategoryRequest>(), Arg.Any<CancellationToken>())
            .Returns(ValueTask.FromResult(
                Result.Failure(new Error(ErrorType.NotFound, "Category.NotFound", "Not found"))));

        var http = await CategoryModule.Delete(Guid.NewGuid(), _mediator);

        await http.ShouldHaveStatusCode(StatusCodes.Status404NotFound);
    }
}
