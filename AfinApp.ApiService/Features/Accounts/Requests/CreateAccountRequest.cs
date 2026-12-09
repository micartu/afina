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
/// Accepted and ignored: the account always goes into the household of the caller. It stays in
/// the contract because clients send it, but it is optional — an import has no family to name and
/// used to post an empty string, which failed to parse as a <see cref="Guid"/>.
/// </param>
public record CreateAccountRequest(string Name, AccountType Type, string Currency, decimal InitialBalance, decimal? CreditLimit = null, [property: JsonConverter(typeof(OptionalGuidConverter))] Guid? FamilyId = null) : IAccountRequest, IRequest<Result<AccountResponse>>;
