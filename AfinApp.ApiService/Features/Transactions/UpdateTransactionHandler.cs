using Mediator;
using AfinApp.Data.Shared;
using AfinApp.Data.Context;
using AfinApp.ApiService.Features.Users;
using FluentValidation;
using AfinApp.ApiService.Features.Transactions.Requests;

namespace AfinApp.ApiService.Features.Transactions;

public class UpdateTransactionHandler(ITransactionRelevantContext ctx, IValidator<ITransactionRequest> val, ITransactionActorGuard actors, IOwnerAccessor owner) : IRequestHandler<UpdateTransactionRequest, Result<TransactionResponse>>
{
    public async ValueTask<Result<TransactionResponse>> Handle(UpdateTransactionRequest req, CancellationToken ct)
    {
        if (!(await val.ValidateAsync(req, ct)).IsValid)
            return new Error(ErrorType.Validation, "Validation.Failed", "Validation failed");
        if (owner.OwnerId is not { } ownerId)
            return OwnershipExtensions.Anonymous();
        if (await actors.FindViolationAsync(req, ct) is { } actorViolation)
            return actorViolation;
        var item = await OwnedLookup.FindTransactionAsync(ctx, req.Id, owner, ct);
        if (item == null)
            return OwnershipExtensions.NotFound("Transaction.NotFound", "Not found");
        item.AccountId = req.AccountId;
        item.CategoryId = req.CategoryId;
        item.ActorUserId = req.ActorUserId;
        item.Amount = req.Amount;
        item.Date = req.Date;
        item.Description = req.Description;
        item.Type = req.Type;
        item.TargetAccountId = req.TargetAccountId;
        await ctx.SaveChangesAsync(ct);
        return item.ConvertToResponse();
    }
}
