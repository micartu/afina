using AfinApp.Data.Entities;

namespace AfinApp.ApiService.Features.Transactions;

public record TransactionResponse(
        Guid Id,
        Guid AccountId,
        Guid? CategoryId,
        Guid? ActorUserId,
        decimal Amount,
        DateTime Date,
        string Description,
        TransactionType Type,
        Guid? TargetAccountId,
        // Keycloak subject of the user who owns the record.
        string OwnerId
        );