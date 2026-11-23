using Mediator;
using AfinApp.Data.Shared;
using AfinApp.Data.Context;
using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Features.Transactions.Requests;

namespace AfinApp.ApiService.Features.Transactions;

public class DeleteTransactionHandler(ITransactionRelevantContext ctx, IOwnerAccessor owner) : IRequestHandler<DeleteTransactionRequest, Result>
{
    public async ValueTask<Result> Handle(DeleteTransactionRequest req, CancellationToken ct)
    {
        var item = await OwnedLookup.FindTransactionAsync(ctx, req.Id, owner, ct);
        if (item == null)
            return OwnershipExtensions.NotFound("Transaction.NotFound", "Not found");
        ctx.Transactions.Remove(item);
        await ctx.SaveChangesAsync(ct);
        return Result.Success();
    }
}
