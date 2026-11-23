using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Shared;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Users;

public class OwnerAccessorTests
{
    private static IOwnerAccessor For(CurrentUser user) =>
        new OwnerAccessor(new FixedUserAccessor(user));

    [Fact]
    public void OwnerIsTheKeycloakSubject()
    {
        var owner = For(new CurrentUser(Guid.NewGuid(), "  kc-subject  ", "a@b.c", "Anna"));

        owner.OwnerId.ShouldBe("kc-subject");
        owner.GetOwner().Value.ShouldBe("kc-subject");
    }

    [Fact]
    public void WithoutASubject_TheEmailIsHashed()
    {
        var owner = For(new CurrentUser(null, null, "Anna@Example.COM", "Anna"));

        // the raw address never becomes an owner id, and case must not create two owners
        owner.OwnerId.ShouldNotBeNull();
        owner.OwnerId.ShouldStartWith("email:");
        owner.OwnerId.ShouldNotContain("anna", Case.Insensitive);
        owner.OwnerId.ShouldBe(OwnerAccessor.Resolve(new CurrentUser(null, null, "anna@example.com", null)));
    }

    [Fact]
    public void WithoutIdentity_NobodyOwnsAnything()
    {
        var owner = For(new CurrentUser(null, null, null, null));

        owner.OwnerId.ShouldBeNull();
        var result = owner.GetOwner();
        result.IsSuccess.ShouldBeFalse();
        result.Error!.Type.ShouldBe(ErrorType.Unauthorized);
        result.Error.Code.ShouldBe("Auth.Unauthorized");
    }

    [Fact]
    public void IsOwnedBy_ComparesAgainstTheCallerOnly()
    {
        var caller = OwnerAccessorStub.SignedIn("kc-subject");
        var somebodyElse = OwnerAccessorStub.SignedIn("other-subject");

        "kc-subject".IsOwnedBy(caller).ShouldBeTrue();
        "kc-subject".IsOwnedBy(somebodyElse).ShouldBeFalse();
        "".IsOwnedBy(caller).ShouldBeFalse();
        "kc-subject".IsOwnedBy(OwnerAccessorStub.Anonymous()).ShouldBeFalse();
    }

    private sealed class FixedUserAccessor(CurrentUser user) : ICurrentUserAccessor
    {
        public CurrentUser Get() => user;
    }
}
