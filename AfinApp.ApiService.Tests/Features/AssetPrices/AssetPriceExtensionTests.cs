using AfinApp.ApiService.Features.AssetPrices;
using AfinApp.Data.Entities;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.AssetPrices;

public class AssetPriceExtensionTests
{
    [Fact]
    public void ConvertToResponse_MapsEntityPropertiesCorrectly()
    {
        var date = DateTime.UtcNow;
        var assetPrice = new AssetPrice
        {
            Id = Guid.NewGuid(),
            AssetId = Guid.NewGuid(),
            Date = date,
            ClosePrice = 3500.50m
        };

        var response = assetPrice.ConvertToResponse();

        response.ShouldNotBeNull();
        response.Id.ShouldBe(assetPrice.Id);
        response.AssetId.ShouldBe(assetPrice.AssetId);
        response.Date.ShouldBe(date);
        response.ClosePrice.ShouldBe(3500.50m);
    }
}
