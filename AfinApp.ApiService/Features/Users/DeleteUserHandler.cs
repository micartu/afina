using Mediator;
using Microsoft.EntityFrameworkCore;
using AfinApp.Data.Shared;
using AfinApp.Data.Context;
using AfinApp.ApiService.Features.Users.Requests;

namespace AfinApp.ApiService.Features.Users;

/// <summary>
/// Removes a family member. Transactions they were attributed to keep the reference,
/// so the history stays intact.
/// </summary>
public class DeleteUserHandler(IFamilyRelevantContext ctx, IFamilyLookup families)
    : IRequestHandler<DeleteUserRequest, Result<bool>>
{
    public async ValueTask<Result<bool>> Handle(DeleteUserRequest req, CancellationToken ct)
    {
        var familyId = await families.FindFamilyIdAsync(ct);
        if (familyId is not { } id)
            return new Error(ErrorType.NotFound, "User.NotFound", "Family member not found");

        var users = await ctx.Users.ToListAsync(ct);
        var item = users.FirstOrDefault(u => u.Id == req.Id && u.FamilyId == id);
        if (item is null)
            return new Error(ErrorType.NotFound, "User.NotFound", "Family member not found");

        ctx.Users.Remove(item);
        await ctx.SaveChangesAsync(ct);
        return true;
    }
}
