using AfinApp.ApiService.Features.Users;
using NSubstitute;
using AfinApp.Data.Shared;

namespace AfinApp.ApiService.Tests.Helpers;

/// <summary>
/// A signed-in caller for tests: the owner id is the Keycloak subject, exactly as the real
/// <see cref="OwnerAccessor"/> derives it.
/// </summary>
public sealed class OwnerAccessorStub : IOwnerAccessor
{
    public const string DefaultOwner = "kc-subject-of-the-caller";

    public OwnerAccessorStub(string? ownerId = DefaultOwner) => OwnerId = ownerId;

    public string? OwnerId { get; }

    public Result<string> GetOwner() =>
        OwnerId is { } owner
            ? owner
            : OwnershipExtensions.Anonymous();

    public static OwnerAccessorStub SignedIn(string? ownerId = DefaultOwner) => new(ownerId);

    public static OwnerAccessorStub Anonymous() => new(null);
}

/// <summary>
/// Fluent helpers to give a mocked <see cref="Microsoft.EntityFrameworkCore.DbSet{T}"/> an
/// enumerable that EF's async LINQ can consume.
/// </summary>
public static class DbSetStubExtensions
{
    public static void ReturnsItems<T>(this Microsoft.EntityFrameworkCore.DbSet<T> set, IEnumerable<T> items)
        where T : class
    {
        ((IAsyncEnumerable<T>)set)
            .GetAsyncEnumerator(Arg.Any<CancellationToken>())
            .Returns(new AsyncEnumeratorStub<T>(items));
    }
}
