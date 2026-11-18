using AfinApp.ApiService.Features.Transactions.Requests;
using FluentValidation;

namespace AfinApp.ApiService.Features.Transactions;

public class TransactionValidator : AbstractValidator<ITransactionRequest>
{
    public TransactionValidator()
    {
        RuleFor(x => x.Description).NotEmpty();
        // the sign of Amount is meaningful (expenses are stored negative), so it is not validated
    }
}
