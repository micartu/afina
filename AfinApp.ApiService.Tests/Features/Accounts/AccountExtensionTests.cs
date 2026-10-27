using AfinApp.ApiService.Features.Accounts;
using AfinApp.Data.Entities;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Accounts;

public class AccountExtensionTests
{
    [Fact]
    public void ToAccountResponse_MapsEntityPropertiesCorrectly()
    {
        var account = new Account
        {
            Id = Guid.NewGuid(),
            FamilyId = Guid.NewGuid(),
            Name = "Checking Account",
            Currency = "USD",
            Type = AccountType.Checking
        };

        var response = account.ConvertToResponse();

        response.ShouldNotBeNull();
        response.Id.ShouldBe(account.Id);
        response.FamilyId.ShouldBe(account.FamilyId);
        response.Name.ShouldBe(account.Name);
        response.Currency.ShouldBe(account.Currency);
    }
}