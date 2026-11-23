using AfinApp.ApiService.Features.Transactions.Requests;
using AfinApp.ApiService.Features.Users;
using AfinApp.Data.Context;
using AfinApp.Data.Shared;
using Microsoft.EntityFrameworkCore;

namespace AfinApp.ApiService.Features.Transactions;

/// <summary>
/// A transaction may only be attributed to one of the caller's own family members. Kept apart
/// from <see cref="TransactionValidator"/> because it needs database access, while the plain
/// rules stay synchronous and testable on their own.
/// </summary>
public interface ITransactionActorGuard
{
    Task<Error?> FindViolationAsync(ITransactionRequest request, CancellationToken ct);
}

public sealed class TransactionActorGuard(IFamilyRelevantContext ctx, IOwnerAccessor owner)
    : ITransactionActorGuard
{
    public async Task<Error?> FindViolationAsync(ITransactionRequest request, CancellationToken ct)
    {
        if (request.ActorUserId is not { } actorId || actorId == Guid.Empty)
            return null;

        if (owner.OwnerId is not { } ownerId)
            return OwnershipExtensions.Anonymous();

        var belongs = await ctx.Users.AnyAsync(u => u.Id == actorId && u.OwnerId == ownerId, ct);
        return belongs
            ? null
            : new Error(ErrorType.Validation, "Validation.Failed", "The family member does not belong to your family");
    }
}
