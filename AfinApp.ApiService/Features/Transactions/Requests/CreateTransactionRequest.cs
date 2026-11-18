using Mediator;
using AfinApp.Data.Shared;
using AfinApp.Data.Entities;

namespace AfinApp.ApiService.Features.Transactions.Requests;

public record CreateTransactionRequest(
        Guid AccountId,
        Guid? CategoryId,
        Guid? ActorUserId,
        decimal Amount,
        DateTime Date,
        string Description,
        TransactionType Type,
        Guid? TargetAccountId,
        // Clients that work offline generate the id themselves, so a record created
        // on the device keeps its identity once it reaches the cloud.
        Guid? Id = null
        ) : ITransactionRequest, IRequest<Result<TransactionResponse>>;