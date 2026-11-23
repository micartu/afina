using Microsoft.EntityFrameworkCore;
using AfinApp.Data.Entities;

namespace AfinApp.Data.Context;

/// <summary>
/// The family feature needs both families and their members, so it exposes both. Only
/// <see cref="Families"/> is declared here: <see cref="Users"/> comes from
/// <see cref="IUsersContext"/> (via <see cref="IFamilyRelevantContext"/>), and declaring it
/// twice makes every <c>ctx.Users</c> access ambiguous.
/// </summary>
public interface IFamilyContext : IDbContextCommon
{
    DbSet<Family> Families { get; set; }
}
