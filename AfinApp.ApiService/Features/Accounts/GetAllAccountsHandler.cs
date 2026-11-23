using Mediator;
using AfinApp.ApiService.Features.Users;
using AfinApp.Data.Context;
using Microsoft.EntityFrameworkCore;
using AfinApp.ApiService.Features.Accounts.Requests;

namespace AfinApp.ApiService.Features.Accounts;

public class GetAllAccountsHandler(IAccountRelevantContext ctx, IOwnerAccessor owner) : IRequestHandler<GetAllAccountsRequest, IEnumerable<AccountResponse>>
{
    public async ValueTask<IEnumerable<AccountResponse>> Handle(GetAllAccountsRequest req, CancellationToken ct)
    {
        if (owner.OwnerId is not { } ownerId)
            return [];

        var items = await ctx.Accounts
            .Where(a => a.OwnerId == ownerId)
            .ToListAsync(ct);
        return items.Select(x => x.ConvertToResponse());
    }
}
