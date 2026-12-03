namespace AfinApp.ApiService.Features.Data;

/// <summary>
/// What the wipe removed, per table. The clients only show "everything was deleted", but the
/// numbers make the outcome of the call checkable (and the tests readable).
/// </summary>
public record DeleteAllDataResponse(
    int Transactions,
    int Holdings,
    int Accounts,
    int Categories,
    int Members,
    int Families);
