using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Features.Users.Requests;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using Microsoft.EntityFrameworkCore;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Users;

public class GetAllUsersHandlerTests
{
    private readonly IFamilyRelevantContext _context = Substitute.For<IFamilyRelevantContext>();
    private readonly IFamilyLookup _families = Substitute.For<IFamilyLookup>();
    private readonly DbSet<User> _users = Substitute.For<DbSet<User>, IAsyncEnumerable<User>>();
    private readonly GetAllUsersHandler _handler;

    public GetAllUsersHandlerTests()
    {
        _context.Users.Returns(_users);
        _handler = new GetAllUsersHandler(_context, _families);
    }

    [Fact]
    public async Task Handle_WhenTheCallerHasNoFamily_ReturnsNoMembers()
    {
        _families.FindFamilyIdAsync(Arg.Any<CancellationToken>()).Returns((Guid?)null);

        var result = (await _handler.Handle(new GetAllUsersRequest(), CancellationToken.None)).ToList();

        result.ShouldBeEmpty();
    }

    [Fact]
    public async Task Handle_WhenTheFamilyHasMembers_ReturnsThemMapped()
    {
        var familyId = Guid.NewGuid();
        var michael = new User
        {
            Id = Guid.NewGuid(),
            FamilyId = familyId,
            Email = "michael@example.com",
            DisplayName = "Michael"
        };
        _families.FindFamilyIdAsync(Arg.Any<CancellationToken>()).Returns(familyId);
        ((IAsyncEnumerable<User>)_users).GetAsyncEnumerator(Arg.Any<CancellationToken>())
            .Returns(new AsyncEnumeratorStub<User>(new[] { michael }));

        var result = (await _handler.Handle(new GetAllUsersRequest(), CancellationToken.None)).ToList();

        result.Count.ShouldBe(1);
        result[0].Id.ShouldBe(michael.Id);
        result[0].FamilyId.ShouldBe(familyId);
        result[0].DisplayName.ShouldBe("Michael");
    }
}

public class CreateUserHandlerTests
{
    private readonly IFamilyRelevantContext _context = Substitute.For<IFamilyRelevantContext>();
    private readonly IFamilyResolver _families = Substitute.For<IFamilyResolver>();
    private readonly DbSet<User> _users = Substitute.For<DbSet<User>, IAsyncEnumerable<User>>();
    private readonly CreateUserHandler _handler;

    public CreateUserHandlerTests()
    {
        _context.Users.Returns(_users);
        _handler = new CreateUserHandler(_context, _families);
    }

    [Fact]
    public async Task Handle_WhenOnlyANameIsGiven_CreatesTheMemberInTheCallersFamily()
    {
        var familyId = Guid.NewGuid();
        _families.ResolveFamilyIdAsync(Arg.Any<CancellationToken>()).Returns(familyId);
        ((IAsyncEnumerable<User>)_users).GetAsyncEnumerator(Arg.Any<CancellationToken>())
            .Returns(new AsyncEnumeratorStub<User>(Array.Empty<User>()));

        var result = await _handler.Handle(new CreateUserRequest(" Anna "), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value!.FamilyId.ShouldBe(familyId);
        // a member who never signs in still needs a stable unique key
        result.Value.Email.ShouldNotBeNullOrEmpty();
        result.Value.DisplayName.ShouldBe("Anna");
    }
}

public class DeleteUserHandlerTests
{
    private readonly IFamilyRelevantContext _context = Substitute.For<IFamilyRelevantContext>();
    private readonly IFamilyLookup _families = Substitute.For<IFamilyLookup>();
    private readonly DbSet<User> _users = Substitute.For<DbSet<User>, IAsyncEnumerable<User>>();
    private readonly DeleteUserHandler _handler;

    public DeleteUserHandlerTests()
    {
        _context.Users.Returns(_users);
        _handler = new DeleteUserHandler(_context, _families);
    }

    [Fact]
    public async Task Handle_WhenTheCallerHasNoFamily_ReportsNotFound()
    {
        _families.FindFamilyIdAsync(Arg.Any<CancellationToken>()).Returns((Guid?)null);

        var result = await _handler.Handle(new DeleteUserRequest(Guid.NewGuid()), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
    }
}
