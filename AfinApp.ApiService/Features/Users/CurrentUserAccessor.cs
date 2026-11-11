using System.Security.Claims;
using System.IdentityModel.Tokens.Jwt;

namespace AfinApp.ApiService.Features.Users;

/// <summary>
/// Describes the caller of the current HTTP request (populated from the Keycloak JWT).
/// </summary>
public sealed record CurrentUser(Guid? Id, string? Email, string? Name)
{
    public bool IsAuthenticated => !string.IsNullOrWhiteSpace(Email) || Id.HasValue;

    /// <summary>Stable lookup key for the user: email is what Keycloak always provides.</summary>
    public string? LookupKey => Email;
}

public interface ICurrentUserAccessor
{
    CurrentUser Get();
}

public sealed class HttpCurrentUserAccessor(IHttpContextAccessor accessor) : ICurrentUserAccessor
{
    public CurrentUser Get()
    {
        var principal = accessor.HttpContext?.User;
        if (principal?.Identity?.IsAuthenticated != true)
            return new CurrentUser(null, null, null);

        var email = principal.FindFirstValue(ClaimTypes.Email)
                    ?? principal.FindFirstValue(JwtRegisteredClaimNames.Email)
                    ?? principal.FindFirstValue("email")
                    ?? principal.FindFirstValue(ClaimTypes.Name)
                    ?? principal.FindFirstValue("preferred_username");

        Guid? id = null;
        var sub = principal.FindFirstValue(ClaimTypes.NameIdentifier)
                  ?? principal.FindFirstValue(JwtRegisteredClaimNames.Sub)
                  ?? principal.FindFirstValue("sub");
        if (Guid.TryParse(sub, out var parsed))
            id = parsed;

        var name = principal.FindFirstValue(ClaimTypes.Name) ?? principal.FindFirstValue("preferred_username");

        return new CurrentUser(id, email, name);
    }
}
