using AfinApp.ApiService.Features.Categories;
using AfinApp.Data.Entities;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Categories;

public class CategoryExtensionTests
{
    [Fact]
    public void ConvertToResponse_MapsEntityPropertiesCorrectly()
    {
        var category = new Category
        {
            Id = Guid.NewGuid(),
            Name = "Groceries",
            Type = TransactionType.Expense,
            HexColor = "#FF0000"
        };

        var response = category.ConvertToResponse();

        response.ShouldNotBeNull();
        response.Id.ShouldBe(category.Id);
        response.Name.ShouldBe("Groceries");
        response.Type.ShouldBe(TransactionType.Expense);
        response.HexColor.ShouldBe("#FF0000");
    }
}
