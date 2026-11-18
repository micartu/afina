using AfinApp.ApiService.Features.Transactions.Requests;
using AfinApp.ApiService.Features.Users;
using AfinApp.Data.Context;
using AfinApp.Data.Shared;
using Microsoft.EntityFrameworkCore;

namespace AfinApp.ApiService.Features.Transactions;

/// <summary>
/// A transaction may only be attributed to a member of the caller's family. Kept apart from
/// <see cref="TransactionValidator"/> because it needs database access, while the plain rules
/// stay synchronous and testable on their own.
/// </summary>
public interface ITransactionActorGuard
{
    Task<Error?> FindViolationAsync(ITransactionRequest request, CancellationToken ct);
}

public sealed class TransactionActorGuard(IFamilyRelevantContext ctx, IFamilyLookup families)
    : ITransactionActorGuard
{
    public async Task<Error?> FindViolationAsync(ITransactionRequest request, CancellationToken ct)
    {
        if (request.ActorUserId is not { } actorId || actorId == Guid.Empty)
            return null;

        var familyId = await families.FindFamilyIdAsync(ct);
        if (familyId is not { } family)
            return new Error(ErrorType.Validation, "Validation.Failed", "Unknown family");

        var users = await ctx.Users.ToListAsync(ct);
        var belongs = users.Any(u => u.Id == actorId && u.FamilyId == family);
        return belongs
            ? null
            : new Error(ErrorType.Validation, "Validation.Failed", "The family member does not belong to your family");
    }
}
