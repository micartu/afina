using Mediator;
using AfinApp.Data.Shared;
using AfinApp.Data.Context;
using FluentValidation;
using AfinApp.ApiService.Features.Accounts.Requests;

namespace AfinApp.ApiService.Features.Accounts;

public class GetAccountByIdHandler(IAccountRelevantContext ctx) : IRequestHandler<GetAccountByIdRequest, Result<AccountResponse>>
{
    public async ValueTask<Result<AccountResponse>> Handle(GetAccountByIdRequest req, CancellationToken ct)
    {
        var item = await ctx.Accounts.FindAsync([req.Id], ct);
        return item != null
            ? item.ConvertToResponse()
            : new Error(ErrorType.NotFound, "Account.NotFound", "Not found");
    }
}