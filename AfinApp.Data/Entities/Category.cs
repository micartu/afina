namespace AfinApp.Data.Entities;

// 4. Categories
public class Category 
{
    public Guid Id { get; set; }
    /// <summary>
    /// Owner of the record: the Keycloak <c>sub</c> of the account that created it
    /// (see <c>CurrentUser.Subject</c>). Reads are filtered on it.
    /// </summary>
    public string OwnerId { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty; // e.g., "Groceries", "Salary"
    public TransactionType Type { get; set; } // Income or Expense
    public string HexColor { get; set; } = "#000000";
}
