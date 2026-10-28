using AfinApp.ApiService.Features.Families;
using AfinApp.ApiService.Features.Families.Requests;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Families;

public class DeleteFamilyHandlerTests
{
    private readonly IFamilyRelevantContext _context = Substitute.For<IFamilyRelevantContext>();
    private readonly DeleteFamilyHandler _handler;

    public DeleteFamilyHandlerTests()
    {
        _handler = new DeleteFamilyHandler(_context);
    }

    [Fact]
    public async Task Handle_WhenFamilyDoesNotExist_ReturnsNotFound()
    {
        var id = Guid.NewGuid();
        _context.Families.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Family?>((Family?)null));

        var result = await _handler.Handle(new DeleteFamilyRequest(id), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Family.NotFound");
        await _context.DidNotReceive().SaveChangesAsync(Arg.Any<CancellationToken>());
    }

    [Fact]
    public async Task Handle_WhenFamilyExists_RemovesAndSaves()
    {
        var family = new Family { Id = Guid.NewGuid(), Name = "Smith Household" };
        _context.Families.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Family?>(family));
        _context.SaveChangesAsync(Arg.Any<CancellationToken>())
            .Returns(Task.FromResult(1));

        var result = await _handler.Handle(new DeleteFamilyRequest(family.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        _context.Families.Received(1).Remove(family);
        await _context.Received(1).SaveChangesAsync(Arg.Any<CancellationToken>());
    }
}
