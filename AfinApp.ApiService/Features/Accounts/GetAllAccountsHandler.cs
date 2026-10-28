using Mediator;
using AfinApp.Data.Context;
using Microsoft.EntityFrameworkCore;
using AfinApp.ApiService.Features.Accounts.Requests;

namespace AfinApp.ApiService.Features.Accounts;

public class GetAllAccountsHandler(IAccountRelevantContext ctx) : IRequestHandler<GetAllAccountsRequest, IEnumerable<AccountResponse>>
{
    public async ValueTask<IEnumerable<AccountResponse>> Handle(GetAllAccountsRequest req, CancellationToken ct)
    {
        var items = await ctx.Accounts.ToListAsync(ct);
        return items.Select(x => x.ConvertToResponse());
    }
}