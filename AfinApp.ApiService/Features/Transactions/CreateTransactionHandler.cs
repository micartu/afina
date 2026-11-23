using Mediator;
using AfinApp.Data.Shared;
using AfinApp.Data.Context;
using AfinApp.ApiService.Features.Users;
using FluentValidation;
using AfinApp.Data.Entities;
using AfinApp.ApiService.Features.Transactions.Requests;

namespace AfinApp.ApiService.Features.Transactions;

public class CreateTransactionHandler(
        ITransactionRelevantContext ctx,
        IValidator<ITransactionRequest> val,
        ITransactionActorGuard actors,
        IOwnerAccessor owner
        ) : IRequestHandler<CreateTransactionRequest, Result<TransactionResponse>>
{
    public async ValueTask<Result<TransactionResponse>> Handle(CreateTransactionRequest req, CancellationToken ct)
    {
        if (!(await val.ValidateAsync(req, ct)).IsValid)
            return new Error(ErrorType.Validation, "Validation.Failed", "Validation failed");
        var ownership = owner.GetOwner();
        if (ownership is not { IsSuccess: true })
            return ownership.Error!;
        var ownerId = ownership.Value!;
        if (await actors.FindViolationAsync(req, ct) is { } actorViolation)
            return actorViolation;
        var item = new Transaction
        {
            Id = req.Id is { } id && id != Guid.Empty ? id : Guid.NewGuid(),
            // The owner is always the caller: a client cannot claim somebody else's record.
            OwnerId = ownerId,
            AccountId = req.AccountId,
            CategoryId = req.CategoryId,
            ActorUserId = req.ActorUserId,
            Amount = req.Amount,
            Date = req.Date,
            Description = req.Description,
            Type = req.Type,
            TargetAccountId = req.TargetAccountId
        };
        ctx.Transactions.Add(item);
        await ctx.SaveChangesAsync(ct);
        return item.ConvertToResponse();
    }
}
