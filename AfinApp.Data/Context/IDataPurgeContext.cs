using Microsoft.EntityFrameworkCore;
using AfinApp.Data.Entities;

namespace AfinApp.Data.Context;

/// <summary>
/// Everything "delete all my records" has to reach: the records of the caller and the holdings of
/// the accounts they own. The other contexts are split by feature; wiping an account spans them
/// all, so this one exposes them together.
/// </summary>
public interface IDataPurgeContext :
    ITransactionContext,
    IAccountContext,
    ICategoryContext,
    IHoldingContext,
    IUsersContext,
    IFamilyContext
{
}
