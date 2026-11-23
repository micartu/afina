namespace AfinApp.Data.Entities;

// 3. Transactions (For cash/bank flow)
public class Transaction
{
    public Guid Id { get; set; }
    public Guid AccountId { get; set; }
    public Guid? CategoryId { get; set; }
    // who exactly initialized the transation (if it matters)
    public Guid? ActorUserId { get; set; }

    /// <summary>
    /// Owner of the record: the Keycloak <c>sub</c> of the account that created it
    /// (see <c>CurrentUser.Subject</c>). Every read is filtered on it, so one signed-in
    /// user never sees the transactions of another.
    /// </summary>
    public string OwnerId { get; set; } = string.Empty;

    public decimal Amount { get; set; } // Positive for income, negative for expense
    public DateTime Date { get; set; }
    public string Description { get; set; } = string.Empty;
    public TransactionType Type { get; set; }

    // For Transfers: points to the destination account
    public Guid? TargetAccountId { get; set; }

    // who initialized the transation (if it matters)
    public User? ActorUser { get; set; } = null;
    public Account Account { get; set; } = null!;
    public Category? Category { get; set; }
}
