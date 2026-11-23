using AfinApp.Data.Context;
using Microsoft.EntityFrameworkCore;

namespace AfinApp.ApiService.Tests.Helpers;

/// <summary>
/// A real <see cref="AfinAppContext"/> over an in-memory store.
///
/// The owner-scoped handlers filter with <c>Where(...)</c> on the DbSet, so the context has to
/// answer as a query provider — a plain substitute cannot. Using the real context keeps those
/// handlers under test exactly as they run against PostgreSQL.
/// </summary>
public static class TestContext
{
    public static AfinAppContext Create()
    {
        var options = new DbContextOptionsBuilder<AfinAppContext>()
            .UseInMemoryDatabase($"afina-{Guid.NewGuid():N}")
            .Options;
        return new AfinAppContext(options);
    }
}
