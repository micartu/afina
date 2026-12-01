using AfinApp.ApiService.Features.Accounts.Requests;
using FluentValidation;

namespace AfinApp.ApiService.Features.Accounts;

public class AccountValidator : AbstractValidator<IAccountRequest>
{
    public AccountValidator()
    {
        RuleFor(x => x.Name).NotEmpty();
        RuleFor(x => x.Currency).NotEmpty().MaximumLength(3);
        // an issuer never grants a negative amount. A missing limit is allowed, because a card
        // can be entered before its contract details are known; the handlers drop the value for
        // every kind of account which is not a credit card.
        RuleFor(x => x.CreditLimit)
            .GreaterThanOrEqualTo(0m)
            .When(x => x.CreditLimit.HasValue)
            .WithMessage("CreditLimit.MustNotBeNegative");
    }
}
