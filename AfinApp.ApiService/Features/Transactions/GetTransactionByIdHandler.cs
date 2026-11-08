using Mediator;
using AfinApp.Data.Shared;
using AfinApp.Data.Context;
using FluentValidation;
using AfinApp.ApiService.Features.Transactions.Requests;

namespace AfinApp.ApiService.Features.Transactions;

public class GetTransactionByIdHandler(
        ITransactionRelevantContext ctx
        ) : IRequestHandler<GetTransactionByIdRequest, Result<TransactionResponse>>
{
    public async ValueTask<Result<TransactionResponse>> Handle(GetTransactionByIdRequest req, CancellationToken ct)
    {
        var item = await ctx.Transactions.FindAsync([req.Id], ct);
        return item != null
            ? item.ConvertToResponse()
            : new Error(ErrorType.NotFound, "Transaction.NotFound", "Not found");
    }
}