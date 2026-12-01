using Mediator;
using AfinApp.Data.Shared;
using AfinApp.Data.Context;
using AfinApp.ApiService.Features.Users;
using FluentValidation;
using AfinApp.Data.Entities;
using AfinApp.ApiService.Features.Accounts.Requests;

namespace AfinApp.ApiService.Features.Accounts;

public class CreateAccountHandler(IAccountRelevantContext ctx, IValidator<IAccountRequest> val, IFamilyResolver families, IOwnerAccessor owner) : IRequestHandler<CreateAccountRequest, Result<AccountResponse>>
{
    public async ValueTask<Result<AccountResponse>> Handle(CreateAccountRequest req, CancellationToken ct)
    {
        if (!(await val.ValidateAsync(req, ct)).IsValid)
            return new Error(ErrorType.Validation, "Validation.Failed", "Validation failed");
        var ownership = owner.GetOwner();
        if (ownership is not { IsSuccess: true })
            return ownership.Error!;
        var ownerId = ownership.Value!;

        // The caller's own family, never the FamilyId the client sent: that would let an
        // account be attached to somebody else's household.
        var family = await families.ResolveFamilyIdAsync(ct);
        if (family is not { IsSuccess: true })
            return family.Error!;

        var item = new Account
        {
            Id = Guid.NewGuid(),
            OwnerId = ownerId,
            FamilyId = family.Value!,
            Name = req.Name,
            Type = req.Type,
            Currency = req.Currency,
            InitialBalance = req.InitialBalance,
            // only a credit card has a limit, so every other kind stores none
            CreditLimit = req.Type == AccountType.CreditCard ? req.CreditLimit : null
        };
        ctx.Accounts.Add(item);
        await ctx.SaveChangesAsync(ct);
        return item.ConvertToResponse();
    }
}
