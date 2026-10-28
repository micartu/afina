using AfinApp.ApiService.Features.Families;
using AfinApp.Data.Entities;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Families;

public class FamilyExtensionTests
{
    [Fact]
    public void ConvertToResponse_MapsEntityPropertiesCorrectly()
    {
        var family = new Family
        {
            Id = Guid.NewGuid(),
            Name = "Smith Household"
        };

        var response = family.ConvertToResponse();

        response.ShouldNotBeNull();
        response.Id.ShouldBe(family.Id);
        response.Name.ShouldBe("Smith Household");
    }
}
