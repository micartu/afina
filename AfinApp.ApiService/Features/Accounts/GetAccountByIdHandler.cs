using Mediator;
using AfinApp.Data.Shared;
using AfinApp.Data.Context;
using AfinApp.ApiService.Features.Users;
using FluentValidation;
using AfinApp.ApiService.Features.Accounts.Requests;

namespace AfinApp.ApiService.Features.Accounts;

public class GetAccountByIdHandler(IAccountRelevantContext ctx, IOwnerAccessor owner) : IRequestHandler<GetAccountByIdRequest, Result<AccountResponse>>
{
    public async ValueTask<Result<AccountResponse>> Handle(GetAccountByIdRequest req, CancellationToken ct)
    {
        var item = await OwnedAccountLookup.FindAsync(ctx, req.Id, owner, ct);
        return item != null
            ? item.ConvertToResponse()
            : new Error(ErrorType.NotFound, "Account.NotFound", "Not found");
    }
}
