using Mediator;
using AfinApp.Data.Shared;
using AfinApp.Data.Entities;

namespace AfinApp.ApiService.Features.Accounts.Requests;

/// <param name="CreditLimit">
/// Maximum amount of a credit card; ignored by the other account kinds and therefore optional.
/// </param>
public record UpdateAccountRequest(Guid Id, Guid FamilyId, string Name, AccountType Type, string Currency, decimal InitialBalance, decimal? CreditLimit = null) : IAccountRequest, IRequest<Result<AccountResponse>>;
