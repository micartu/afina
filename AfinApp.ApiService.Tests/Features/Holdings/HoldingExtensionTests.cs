using AfinApp.ApiService.Features.Holdings;
using AfinApp.Data.Entities;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Holdings;

public class HoldingExtensionTests
{
    [Fact]
    public void ConvertToResponse_MapsEntityPropertiesCorrectly()
    {
        var holding = new Holding
        {
            Id = Guid.NewGuid(),
            AccountId = Guid.NewGuid(),
            AssetId = Guid.NewGuid(),
            Quantity = 5.25m,
            AverageCostBasis = 100m
        };

        var response = holding.ConvertToResponse();

        response.ShouldNotBeNull();
        response.Id.ShouldBe(holding.Id);
        response.AccountId.ShouldBe(holding.AccountId);
        response.AssetId.ShouldBe(holding.AssetId);
        response.Quantity.ShouldBe(5.25m);
        response.AverageCostBasis.ShouldBe(100m);
    }
}
