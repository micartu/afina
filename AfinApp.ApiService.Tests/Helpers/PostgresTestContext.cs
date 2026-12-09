using AfinApp.Data.Context;
using Microsoft.EntityFrameworkCore;
using Xunit;

namespace AfinApp.ApiService.Tests.Helpers;

/// <summary>
/// A real <see cref="AfinAppContext"/> over PostgreSQL, for the cases the in-memory provider
/// cannot answer.
///
/// The in-memory store has no foreign keys and does not support <c>ExecuteDelete</c>, so it can
/// never tell a working deletion from one PostgreSQL rejects with <c>23503</c>. The tests which
/// care use this fixture instead and are skipped when no server is reachable, so a plain
/// <c>dotnet test</c> still runs offline.
/// </summary>
public sealed class PostgresTestContext : IAsyncLifetime
{
    /// <summary>
    /// The server the tests run against, for example
    /// <c>Host=localhost;Port=55432;Username=postgres;Password=postgres</c>. Every test gets its
    /// own database on it, so they neither share rows nor race each other.
    /// </summary>
    public const string ConnectionVariable = "AFINA_TEST_POSTGRES";

    private string? _database;

    public AfinAppContext Context { get; private set; } = null!;

    public static bool IsAvailable => !string.IsNullOrWhiteSpace(Connection);

    private static string? Connection => Environment.GetEnvironmentVariable(ConnectionVariable);

    public async Task InitializeAsync()
    {
        if (!IsAvailable)
            return;

        _database = $"afina_test_{Guid.NewGuid():N}";
        var admin = new DbContextOptionsBuilder<AfinAppContext>().UseNpgsql(Connection).Options;
        await using (var db = new AfinAppContext(admin))
        {
            await db.Database.ExecuteSqlRawAsync($"CREATE DATABASE \"{_database}\"");
        }

        Context = new AfinAppContext(
            new DbContextOptionsBuilder<AfinAppContext>()
                .UseNpgsql($"{Connection};Database={_database}")
                .Options);
        // the same schema the deployed service has: the migrations are what create the
        // foreign keys the handler has to respect
        await Context.Database.MigrateAsync();
    }

    public async Task DisposeAsync()
    {
        if (!IsAvailable || _database is null)
            return;

        await Context.DisposeAsync();
        var admin = new DbContextOptionsBuilder<AfinAppContext>().UseNpgsql(Connection).Options;
        await using var db = new AfinAppContext(admin);
        await db.Database.ExecuteSqlRawAsync($"DROP DATABASE IF EXISTS \"{_database}\" WITH (FORCE)");
    }
}

/// <summary>Skips a PostgreSQL-only test instead of failing it on a machine without a server.</summary>
public sealed class PostgresFactAttribute : FactAttribute
{
    public PostgresFactAttribute()
    {
        if (!PostgresTestContext.IsAvailable)
            Skip = $"Set {PostgresTestContext.ConnectionVariable} to a PostgreSQL server to run this test.";
    }
}
