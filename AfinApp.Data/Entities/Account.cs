namespace AfinApp.Data.Entities;

using System.ComponentModel.DataAnnotations;

// 2. Accounts (Bank, Cash, and Investment accounts live here)
public class Account
{
    public Guid Id { get; set; }
    public Guid FamilyId { get; set; } // Shared across the family
    /// <summary>
    /// Owner of the record: the Keycloak <c>sub</c> of the account that created it
    /// (see <c>CurrentUser.Subject</c>). Every read is filtered on it.
    /// </summary>
    public string OwnerId { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty; // e.g., "Chase Checking", "Vanguard Brokerage"
    public AccountType Type { get; set; }
    public string Currency { get; set; } = "RUB";
    public decimal InitialBalance { get; set; }
    /// <summary>
    /// Maximum amount the card issuer granted. Only meaningful for
    /// <see cref="AccountType.CreditCard"/> and <c>null</c> for every other kind of account.
    /// </summary>
    public decimal? CreditLimit { get; set; }

    public ICollection<Transaction> Transactions { get; set; } = new List<Transaction>();
    public ICollection<Holding> Holdings { get; set; } = new List<Holding>(); // Only used if Type == Investment
}
