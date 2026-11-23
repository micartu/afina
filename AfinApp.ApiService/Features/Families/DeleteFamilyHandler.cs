using Mediator;
using AfinApp.Data.Shared;
using AfinApp.Data.Context;
using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Features.Families.Requests;
using Microsoft.EntityFrameworkCore;

namespace AfinApp.ApiService.Features.Families;

/// <summary>
/// Removes one of the caller's families together with the members it contains. Members are
/// removed explicitly: the relationship has no cascade configured, so leaving them behind would
/// keep a deleted household's member list resolvable.
/// </summary>
public class DeleteFamilyHandler(IFamilyRelevantContext ctx, IOwnerAccessor owner) : IRequestHandler<DeleteFamilyRequest, Result>
{
    public async ValueTask<Result> Handle(DeleteFamilyRequest req, CancellationToken ct)
    {
        var item = await ctx.Families.FindAsync([req.Id], ct);
        if (item == null || !item.OwnerId.IsOwnedBy(owner))
            return new Error(ErrorType.NotFound, "Family.NotFound", "Not found");

        var members = await ctx.Users.Where(u => u.FamilyId == item.Id).ToListAsync(ct);
        ctx.Users.RemoveRange(members);
        ctx.Families.Remove(item);
        await ctx.SaveChangesAsync(ct);
        return Result.Success();
    }
}
