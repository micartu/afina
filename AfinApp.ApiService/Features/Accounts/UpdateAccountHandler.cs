using Mediator;
using AfinApp.Data.Shared;
using AfinApp.Data.Context;
using AfinApp.ApiService.Features.Users;
using FluentValidation;
using AfinApp.Data.Entities;
using AfinApp.ApiService.Features.Accounts.Requests;

namespace AfinApp.ApiService.Features.Accounts;

public class UpdateAccountHandler(IAccountRelevantContext ctx, IValidator<IAccountRequest> val, IOwnerAccessor owner) : IRequestHandler<UpdateAccountRequest, Result<AccountResponse>>
{
    public async ValueTask<Result<AccountResponse>> Handle(UpdateAccountRequest req, CancellationToken ct)
    {
        if (!(await val.ValidateAsync(req, ct)).IsValid)
            return new Error(ErrorType.Validation, "Validation.Failed", "Validation failed");
        var item = await OwnedAccountLookup.FindAsync(ctx, req.Id, owner, ct);
        if (item == null)
            return new Error(ErrorType.NotFound, "Account.NotFound", "Not found");
        // FamilyId stays as it is: an account cannot be moved into another household by editing it.
        item.Name = req.Name;
        item.Type = req.Type;
        item.Currency = req.Currency;
        item.InitialBalance = req.InitialBalance;
        // changing the kind away from a credit card drops the limit it carried
        item.CreditLimit = req.Type == AccountType.CreditCard ? req.CreditLimit : null;
        await ctx.SaveChangesAsync(ct);
        return item.ConvertToResponse();
    }
}
