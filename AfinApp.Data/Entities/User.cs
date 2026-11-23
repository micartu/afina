namespace AfinApp.Data.Entities;

using System.ComponentModel.DataAnnotations;

public class User
{
    [Key]
    public Guid Id { get; set; }
    public Guid FamilyId { get; set; }
    public string Email { get; set; } = string.Empty;
    public string DisplayName { get; set; } = string.Empty;

    /// <summary>
    /// Owner of the record: the Keycloak <c>sub</c> of the account that created it
    /// (see <c>CurrentUser.Subject</c>). For the family member who signs in this is their own
    /// <c>sub</c>; members added by hand (who never sign in) carry the <c>sub</c> of whoever
    /// added them, so a family's member list stays private to the account that owns it.
    /// </summary>
    public string OwnerId { get; set; } = string.Empty;

    /// <summary>
    /// Set when this member is the signed-in Keycloak user, whose token already identifies them
    /// (<c>sub</c>). <c>null</c> for members that were merely named by an import or added
    /// manually, so the same e-mail can belong to different families without clashing.
    /// </summary>
    public string? KeycloakSubject { get; set; }

    public Family Family { get; set; } = null!;
}
