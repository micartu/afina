using AfinApp.ApiService.Features.Assets;
using AfinApp.Data.Entities;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Assets;

public class AssetExtensionTests
{
    [Fact]
    public void ConvertToResponse_MapsEntityPropertiesCorrectly()
    {
        var asset = new Asset
        {
            Id = Guid.NewGuid(),
            Ticker = "AAPL",
            Name = "Apple Inc.",
            AssetType = AssetType.Stock
        };

        var response = asset.ConvertToResponse();

        response.ShouldNotBeNull();
        response.Id.ShouldBe(asset.Id);
        response.Ticker.ShouldBe("AAPL");
        response.Name.ShouldBe("Apple Inc.");
        response.AssetType.ShouldBe(AssetType.Stock);
    }
}
