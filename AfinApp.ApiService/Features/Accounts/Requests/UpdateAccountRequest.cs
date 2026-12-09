using Mediator;
using System.Text.Json.Serialization;
using AfinApp.ApiService.Helpers;
using AfinApp.Data.Shared;
using AfinApp.Data.Entities;

namespace AfinApp.ApiService.Features.Accounts.Requests;

/// <param name="CreditLimit">
/// Maximum amount of a credit card; ignored by the other account kinds and therefore optional.
/// </param>
/// <param name="FamilyId">
/// Accepted and ignored: an account keeps the family it already belongs to, so editing it can
/// never move it into another household. Optional for the same reason as on create.
/// </param>
public record UpdateAccountRequest(Guid Id, string Name, AccountType Type, string Currency, decimal InitialBalance, decimal? CreditLimit = null, [property: JsonConverter(typeof(OptionalGuidConverter))] Guid? FamilyId = null) : IAccountRequest, IRequest<Result<AccountResponse>>;
