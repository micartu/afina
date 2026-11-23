using System.Security.Claims;
using System.IdentityModel.Tokens.Jwt;

namespace AfinApp.ApiService.Features.Users;

/// <summary>
/// Describes the caller of the current HTTP request (populated from the Keycloak JWT).
/// </summary>
/// <param name="Id">
/// The Keycloak <c>sub</c> when it happens to be a UUID (the realm's seeded users use UUIDs),
/// <c>null</c> otherwise.
/// </param>
/// <param name="Subject">
/// The raw Keycloak <c>sub</c>: the only identifier that is stable, unique and never
/// reassigned for an account, which is why it is what records are owned by.
/// </param>
public sealed record CurrentUser(Guid? Id, string? Subject, string? Email, string? Name)
{
    public bool IsAuthenticated => !string.IsNullOrWhiteSpace(Subject);

    /// <summary>Stable lookup key for the user: the Keycloak subject.</summary>
    public string? LookupKey => Subject;
}

public interface ICurrentUserAccessor
{
    CurrentUser Get();

    /// <summary>The entitlement check the rest of the app is written against: is anyone signed in?</summary>
    bool IsAuthenticated => Get().IsAuthenticated;
}

public sealed class HttpCurrentUserAccessor(IHttpContextAccessor accessor) : ICurrentUserAccessor
{
    public CurrentUser Get()
    {
        var principal = accessor.HttpContext?.User;
        if (principal?.Identity?.IsAuthenticated != true)
            return new CurrentUser(null, null, null, null);

        var email = principal.FindFirstValue(ClaimTypes.Email)
                    ?? principal.FindFirstValue(JwtRegisteredClaimNames.Email)
                    ?? principal.FindFirstValue("email")
                    ?? principal.FindFirstValue("preferred_username");

        var sub = principal.FindFirstValue(ClaimTypes.NameIdentifier)
                  ?? principal.FindFirstValue(JwtRegisteredClaimNames.Sub)
                  ?? principal.FindFirstValue("sub");

        Guid? id = null;
        if (Guid.TryParse(sub, out var parsed))
            id = parsed;

        var name = principal.FindFirstValue("name")
                   ?? principal.FindFirstValue(ClaimTypes.Name)
                   ?? principal.FindFirstValue("preferred_username");

        // An empty subject cannot identify anybody: treat the caller as anonymous instead of
        // letting every such request share one owner (and therefore one another's data).
        if (string.IsNullOrWhiteSpace(sub))
            return new CurrentUser(null, null, email, name);

        return new CurrentUser(id, sub.Trim(), email, name);
    }
}