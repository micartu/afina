namespace AfinApp.Data.Context;

using AfinApp.Data.Entities;
using Microsoft.EntityFrameworkCore;

public class AfinAppContext(DbContextOptions<AfinAppContext> options) : DbContext(options),
    IUsersContext,
    IAccountRelevantContext,
    IAccountContext,
    ITransactionRelevantContext,
    ITransactionContext,
    ICategoryRelevantContext,
    ICategoryContext,
    IAssetContext,
    IAssetRelevantContext,
    IAssetPriceContext,
    IAssetPriceRelevantContext,
    IHoldingContext,
    IHoldingRelevantContext,
    IFamilyRelevantContext,
    IFamilyContext,
    IDataPurgeContext
{
    public DbSet<User> Users { get; set; }

    public DbSet<Family> Families { get; set; }
    public DbSet<Account> Accounts { get; set; }
    public DbSet<Transaction> Transactions { get; set; }
    public DbSet<Category> Categories { get; set; }
    public DbSet<Asset> Assets { get; set; }
    public DbSet<Holding> Holdings { get; set; }
    public DbSet<AssetPrice> AssetPrices { get; set; }

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        base.OnModelCreating(modelBuilder);

        // Every private table is read by its owner, so each one is indexed on it. Only the
        // signed-in members of a family carry a Keycloak subject, and it is unique: one person
        // must not end up with two member rows.
        modelBuilder.Entity<Family>().HasIndex(f => f.OwnerId);
        modelBuilder.Entity<User>().HasIndex(u => u.OwnerId);
        modelBuilder.Entity<User>()
            .HasIndex(u => u.KeycloakSubject)
            .IsUnique()
            .HasFilter("\"KeycloakSubject\" IS NOT NULL");
        modelBuilder.Entity<Account>().HasIndex(a => a.OwnerId);
        modelBuilder.Entity<Category>().HasIndex(c => c.OwnerId);
        modelBuilder.Entity<Transaction>().HasIndex(t => t.OwnerId);
    }
}