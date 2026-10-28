namespace AfinApp.ApiService.Tests.Helpers;

/// <summary>
/// Lets tests enumerate an in-memory collection through EF's async pipeline
/// (ToListAsync on a mocked DbSet goes through IAsyncEnumerable).
/// </summary>
public class AsyncEnumeratorStub<T>(IEnumerable<T> items) : IAsyncEnumerator<T>
{
    private readonly IEnumerator<T> _enumerator = items.GetEnumerator();

    public T Current => _enumerator.Current;

    public ValueTask<bool> MoveNextAsync() => new(_enumerator.MoveNext());

    public ValueTask DisposeAsync()
    {
        _enumerator.Dispose();
        return ValueTask.CompletedTask;
    }
}
