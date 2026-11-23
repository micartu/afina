using AfinApp.Data.Shared;

namespace AfinApp.ApiService.Features.Users;

/// <summary>
/// Identifies the caller as a data owner. Every private record (family, member, account,
/// category, transaction) stores its owner in an <c>OwnerId</c> column, and every read filters on
/// it, so two users of the same deployment can never see each other's data.
///
/// The owner value is the Keycloak <c>sub</c> of the caller, or — when the token carries no
/// subject at all — the hashed e-mail claim. Both values are stable and unique per person, which
/// is what the ownership column needs.
/// </summary>
public interface IOwnerAccessor
{
    /// <summary>
    /// Owner of the current request, or <c>null</c> when nobody (identifiable) is signed in.
    /// Callers must treat <c>null</c> as "no data", never as "all data".
    /// </summary>
    string? OwnerId { get; }

    /// <summary>
    /// The owner id, or a ready-made <see cref="ErrorType.Unauthorized"/> error when the request
    /// has no identifiable caller. Use it as:
    /// <code>
    /// var ownership = owner.GetOwner();
    /// if (ownership is not { IsSuccess: true }) return ownership.Error!;
    /// var ownerId = ownership.Value!;
    /// </code>
    /// </summary>
    Result<string> GetOwner();
}

public sealed class OwnerAccessor(ICurrentUserAccessor currentUser) : IOwnerAccessor
{
    private const string EmailPrefix = "email:";

    public string? OwnerId => Resolve(currentUser.Get());

    public Result<string> GetOwner()
    {
        if (OwnerId is { } owner)
            return owner;

        return OwnershipExtensions.Anonymous();
    }

    internal static string? Resolve(CurrentUser user)
    {
        if (!string.IsNullOrWhiteSpace(user.Subject))
            return user.Subject.Trim();

        // Keycloak always maps e-mail into the access token (the "email" scope is default), so a
        // token without "sub" is exotic, but it still has to be scoped to its holder rather than
        // being treated as anonymous.
        if (!string.IsNullOrWhiteSpace(user.Email))
            return EmailPrefix + Convert.ToHexString(
                System.Security.Cryptography.SHA256.HashData(
                    System.Text.Encoding.UTF8.GetBytes(user.Email.Trim().ToLowerInvariant())));

        return null;
    }
}
