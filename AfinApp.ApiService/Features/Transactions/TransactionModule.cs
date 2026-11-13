using Carter;
using Mediator;
using System.Text.Json;
using AfinApp.Data.Shared;
using AfinApp.ApiService.Helpers;
using AfinApp.ApiService.Features.Transactions.Requests;

namespace AfinApp.ApiService.Features.Transactions;

public class TransactionModule : ICarterModule
{
    public void AddRoutes(IEndpointRouteBuilder app)
    {
        var end = app.MapGroup(Const.apiTransactions).RequireAuthorization();
        end.MapGet("", GetAll);
        end.MapGet("{id}", GetById);
        end.MapPost("", Create);
        end.MapPost("import", Import).DisableAntiforgery();
        end.MapPut("{id}", Update);
        end.MapDelete("{id}", Delete);
    }

    public static async Task<IResult> Import(HttpRequest http, IMediator m)
    {
        string? csv = null;

        if (http.HasFormContentType)
        {
            var form = await http.ReadFormAsync();
            var file = form.Files.GetFile("file");

            if (file is not null && file.Length > 0)
            {
                using var reader = new StreamReader(file.OpenReadStream());
                csv = await reader.ReadToEndAsync();
            }
            else
            {
                csv = form["csv"].FirstOrDefault();
            }
        }

        if (csv is null && http.ContentType?.Contains("text/csv", StringComparison.OrdinalIgnoreCase) == true)
        {
            using var reader = new StreamReader(http.Body);
            csv = await reader.ReadToEndAsync();
        }

        // The web frontend posts `ImportTransactionsRequest { csv }` as JSON, mirroring the
        // C# record. Bind it explicitly: a record with a single string property cannot be
        // inferred as an [FromBody] parameter here because the handler owns the HttpRequest.
        if (string.IsNullOrWhiteSpace(csv) &&
            http.ContentType?.Contains("application/json", StringComparison.OrdinalIgnoreCase) == true)
        {
            try
            {
                var req = await http.ReadFromJsonAsync<ImportTransactionsRequest>();
                csv = req?.Csv;
            }
            catch (JsonException)
            {
                return Results.BadRequest("Malformed JSON body; expected { \"csv\": \"...\" }.");
            }
        }

        if (string.IsNullOrWhiteSpace(csv))
            return Results.BadRequest("No CSV file or content was supplied.");

        var r = await m.Send(new ImportTransactionsRequest(csv));
        return r.IsSuccess
            ? Results.Ok(r.Value)
            : ApiResultHelper.HandleError(r.Error, "Error");
    }

    public static async Task<IResult> GetAll(IMediator m) =>
        Results.Ok(await m.Send(new GetAllTransactionsRequest()));

    public static async Task<IResult> GetById(Guid id, IMediator m)
    {
        var r = await m.Send(new GetTransactionByIdRequest(id));
        return r.IsSuccess
            ? Results.Ok(r.Value)
            : ApiResultHelper.HandleError(r.Error, "Error");
    }

    public static async Task<IResult> Create(CreateTransactionRequest req, IMediator m)
    {
        var r = await m.Send(req);
        return r.IsSuccess
            ? Results.Created($"{Const.apiTransactions}/{r.Value!.Id}", r.Value)
            : ApiResultHelper.HandleError(r.Error, "Error");
    }

    public static async Task<IResult> Update(Guid id, UpdateTransactionRequest req, IMediator m)
    {
        var r = await m.Send(req with { Id = id });
        return r.IsSuccess
            ? Results.Ok(r.Value)
            : ApiResultHelper.HandleError(r.Error, "Error");
    }

    public static async Task<IResult> Delete(Guid id, IMediator m)
    {
        var r = await m.Send(new DeleteTransactionRequest(id));
        return r.IsSuccess
            ? Results.NoContent()
            : ApiResultHelper.HandleError(r.Error, "Error");
    }
}