using AfinApp.ApiService.Features.Families;
using AfinApp.ApiService.Features.Families.Requests;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using Microsoft.EntityFrameworkCore;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Families;

public class GetAllFamiliesHandlerTests
{
    private readonly IFamilyRelevantContext _context = Substitute.For<IFamilyRelevantContext>();
    private readonly DbSet<Family> _families = Substitute.For<DbSet<Family>, IAsyncEnumerable<Family>>();
    private readonly GetAllFamiliesHandler _handler;

    public GetAllFamiliesHandlerTests()
    {
        _context.Families.Returns(_families);
        _handler = new GetAllFamiliesHandler(_context);
    }

    [Fact]
    public async Task Handle_WhenFamiliesExist_ReturnsAllFamiliesMapped()
    {
        var smiths = new Family { Id = Guid.NewGuid(), Name = "Smith Household" };
        var does = new Family { Id = Guid.NewGuid(), Name = "Doe Household" };
        ((IAsyncEnumerable<Family>)_families).GetAsyncEnumerator(Arg.Any<CancellationToken>())
            .Returns(new AsyncEnumeratorStub<Family>(new[] { smiths, does }));

        var result = await _handler.Handle(new GetAllFamiliesRequest(), CancellationToken.None);

        var responses = result.ToList();
        responses.Count.ShouldBe(2);
        responses.Single(x => x.Name == "Smith Household").Id.ShouldBe(smiths.Id);
        responses.Single(x => x.Name == "Doe Household").Id.ShouldBe(does.Id);
    }

    [Fact]
    public async Task Handle_WhenNoFamiliesExist_ReturnsEmptyCollection()
    {
        ((IAsyncEnumerable<Family>)_families).GetAsyncEnumerator(Arg.Any<CancellationToken>())
            .Returns(new AsyncEnumeratorStub<Family>(Array.Empty<Family>()));

        var result = await _handler.Handle(new GetAllFamiliesRequest(), CancellationToken.None);

        result.ShouldBeEmpty();
    }
}
