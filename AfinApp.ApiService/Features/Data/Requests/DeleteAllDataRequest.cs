using Mediator;
using AfinApp.Data.Shared;

namespace AfinApp.ApiService.Features.Data.Requests;

/// <summary>
/// "Delete everything I have": removes every record the caller owns — transactions, holdings of
/// their accounts, accounts, categories, family members and the family itself.
///
/// The request carries no id: the owner is always the signed-in caller, so nobody can ask for
/// somebody else's rows.
/// </summary>
public record DeleteAllDataRequest : IRequest<Result<DeleteAllDataResponse>>;
