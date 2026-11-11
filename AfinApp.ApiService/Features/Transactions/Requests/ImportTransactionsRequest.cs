using AfinApp.Data.Shared;
using Mediator;

namespace AfinApp.ApiService.Features.Transactions.Requests;

/// <summary>
/// Imports the raw CSV text into the family of the current user.
/// </summary>
public record ImportTransactionsRequest(string? Csv) : IRequest<Result<ImportResult>>;
