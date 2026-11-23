using AfinApp.Data.Context;
using AfinApp.Data.Shared;

namespace AfinApp.ApiService.Features.Users;

/// <summary>
/// Ownership rules shared by every feature: a row belongs to exactly one user (its
/// <c>OwnerId</c>), and a request may only touch the rows of the caller.
/// </summary>
public static class OwnershipExtensions
{
    /// <summary>True when the row belongs to the signed-in caller.</summary>
    public static bool IsOwnedBy(this string rowOwnerId, IOwnerAccessor owner) =>
        !string.IsNullOrEmpty(rowOwnerId) &&
        string.Equals(rowOwnerId, owner.OwnerId, StringComparison.Ordinal);

    /// <summary>The error every "read by id" endpoint returns for a row of somebody else.</summary>
    public static Error NotFound(string code, string message) =>
        new(ErrorType.NotFound, code, message);

    /// <summary>The error used when the request carries no identifiable caller.</summary>
    public static Error Anonymous() =>
        new(ErrorType.Unauthorized, "Auth.Unauthorized", "The request is not associated with a signed-in user");
}
