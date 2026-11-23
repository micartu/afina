using Mediator;
using AfinApp.ApiService.Features.Users;
using AfinApp.Data.Context;
using Microsoft.EntityFrameworkCore;
using AfinApp.ApiService.Features.Transactions.Requests;

namespace AfinApp.ApiService.Features.Transactions;

/// <summary>
/// Lists the caller's transactions only: rows owned by anybody else are invisible.
/// </summary>
public class GetAllTransactionsHandler(
        ITransactionRelevantContext ctx,
        IOwnerAccessor owner
        ) : IRequestHandler<GetAllTransactionsRequest, IEnumerable<TransactionResponse>>
{
    public async ValueTask<IEnumerable<TransactionResponse>> Handle(GetAllTransactionsRequest req, CancellationToken ct)
    {
        if (owner.OwnerId is not { } ownerId)
            return [];

        var items = await ctx.Transactions
            .Where(t => t.OwnerId == ownerId)
            .ToListAsync(ct);
        return items.Select(x => x.ConvertToResponse());
    }
}
