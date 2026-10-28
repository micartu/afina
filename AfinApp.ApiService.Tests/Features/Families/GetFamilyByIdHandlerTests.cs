using AfinApp.ApiService.Features.Families;
using AfinApp.ApiService.Features.Families.Requests;
using AfinApp.Data.Context;
using AfinApp.Data.Entities;
using NSubstitute;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Families;

public class GetFamilyByIdHandlerTests
{
    private readonly IFamilyRelevantContext _context = Substitute.For<IFamilyRelevantContext>();
    private readonly GetFamilyByIdHandler _handler;

    public GetFamilyByIdHandlerTests()
    {
        _handler = new GetFamilyByIdHandler(_context);
    }

    [Fact]
    public async Task Handle_WhenFamilyNotFound_ReturnsNotFoundError()
    {
        var id = Guid.NewGuid();
        _context.Families.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Family?>((Family?)null));

        var result = await _handler.Handle(new GetFamilyByIdRequest(id), CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error.ShouldNotBeNull();
        result.Error.Code.ShouldBe("Family.NotFound");
    }

    [Fact]
    public async Task Handle_WhenFamilyExists_ReturnsFamilyResponse()
    {
        var family = new Family { Id = Guid.NewGuid(), Name = "Smith Household" };

        _context.Families.FindAsync(Arg.Any<object[]>(), Arg.Any<CancellationToken>())
            .Returns(new ValueTask<Family?>(family));

        var result = await _handler.Handle(new GetFamilyByIdRequest(family.Id), CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        result.Value.ShouldNotBeNull();
        result.Value.Id.ShouldBe(family.Id);
        result.Value.Name.ShouldBe("Smith Household");
    }
}
