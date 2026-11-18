using AfinApp.Data.Entities;

namespace AfinApp.ApiService.Features.Users;

/// <summary>
/// A family member a transaction can be attributed to.
/// </summary>
public record UserResponse(
    Guid Id,
    Guid FamilyId,
    string Email,
    string DisplayName
);

public static class UserExtensions
{
    public static UserResponse ConvertToResponse(this User i) =>
        new(i.Id, i.FamilyId, i.Email, i.DisplayName);
}
