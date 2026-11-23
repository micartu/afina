using Mediator;
using AfinApp.Data.Shared;
using AfinApp.Data.Context;
using AfinApp.ApiService.Features.Users;
using FluentValidation;
using AfinApp.ApiService.Features.Transactions.Requests;

namespace AfinApp.ApiService.Features.Transactions;

public class GetTransactionByIdHandler(
        ITransactionRelevantContext ctx,
        IOwnerAccessor owner
        ) : IRequestHandler<GetTransactionByIdRequest, Result<TransactionResponse>>
{
    public async ValueTask<Result<TransactionResponse>> Handle(GetTransactionByIdRequest req, CancellationToken ct)
    {
        var item = await ctx.Transactions.FindAsync([req.Id], ct);

        // A row of another user is reported as missing rather than forbidden: the caller has no
        // business learning that somebody else's transaction id exists.
        return item != null && item.OwnerId.IsOwnedBy(owner)
            ? item.ConvertToResponse()
            : OwnershipExtensions.NotFound("Transaction.NotFound", "Not found");
    }
}
