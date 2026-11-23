namespace AfinApp.Data.Entities;

// 1. Family & Users (Supports multiple family members)
public class Family 
{
    public Guid Id { get; set; }
    public string Name { get; set; } = string.Empty;

    /// <summary>
    /// Owner of the record: the Keycloak <c>sub</c> of the account that created it
    /// (see <c>CurrentUser.Subject</c>). A family is private to the user who created it;
    /// members (<see cref="User"/>) only exist inside it.
    /// </summary>
    public string OwnerId { get; set; } = string.Empty;

    public ICollection<User> Users { get; set; } = new List<User>();
}
