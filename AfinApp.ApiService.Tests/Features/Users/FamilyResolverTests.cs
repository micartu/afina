using AfinApp.ApiService.Features.Users;
using AfinApp.ApiService.Tests.Helpers;
using AfinApp.Data.Entities;
using AfinApp.Data.Shared;
using Microsoft.EntityFrameworkCore;
using Shouldly;
using Xunit;

namespace AfinApp.ApiService.Tests.Features.Users;

public class FamilyResolverTests
{
    private const string Caller = "kc-subject-of-the-caller";

    private static FamilyResolver Resolver(
        AfinApp.Data.Context.AfinAppContext context, string? subject = Caller, string? email = "anna@example.com", string? name = "Anna")
        => new(context, context, context, context,
            new StubUserAccessor(new CurrentUser(null, subject, email, name)),
            OwnerAccessorStub.SignedIn(subject));

    [Fact]
    public async Task FirstUse_CreatesAPrivateFamilyAndTheCallerAsItsMember()
    {
        using var context = TestContext.Create();

        var result = await Resolver(context).ResolveFamilyIdAsync(CancellationToken.None);

        result.IsSuccess.ShouldBeTrue();
        var family = await context.Families.SingleAsync();
        family.Id.ShouldBe(result.Value);
        family.OwnerId.ShouldBe(Caller);
        family.Name.ShouldBe("Anna's family");

        var member = await context.Users.SingleAsync();
        member.FamilyId.ShouldBe(family.Id);
        member.OwnerId.ShouldBe(Caller);
        member.KeycloakSubject.ShouldBe(Caller);
        member.Email.ShouldBe("anna@example.com");
    }

    [Fact]
    public async Task SecondUse_ReusesTheSameFamily()
    {
        using var context = TestContext.Create();

        var first = await Resolver(context).ResolveFamilyIdAsync(CancellationToken.None);
        var second = await Resolver(context).ResolveFamilyIdAsync(CancellationToken.None);

        second.Value.ShouldBe(first.Value);
        (await context.Families.CountAsync()).ShouldBe(1);
        (await context.Users.CountAsync()).ShouldBe(1);
    }

    [Fact]
    public async Task AnotherCaller_NeverJoinsAnExistingFamily()
    {
        using var context = TestContext.Create();
        var mine = await Resolver(context).ResolveFamilyIdAsync(CancellationToken.None);

        var other = new FamilyResolver(context, context, context, context,
            new StubUserAccessor(new CurrentUser(null, "another-subject", "bob@example.com", "Bob")),
            OwnerAccessorStub.SignedIn("another-subject"));
        var theirs = await other.ResolveFamilyIdAsync(CancellationToken.None);

        theirs.Value.ShouldNotBe(mine.Value);
        (await context.Families.CountAsync()).ShouldBe(2);
    }

    [Fact]
    public async Task AnonymousCaller_IsUnauthorizedAndCreatesNothing()
    {
        using var context = TestContext.Create();
        var resolver = new FamilyResolver(context, context, context, context,
            new StubUserAccessor(new CurrentUser(null, null, null, null)),
            OwnerAccessorStub.Anonymous());

        var result = await resolver.ResolveFamilyIdAsync(CancellationToken.None);

        result.IsSuccess.ShouldBeFalse();
        result.Error!.Type.ShouldBe(ErrorType.Unauthorized);
        (await context.Families.CountAsync()).ShouldBe(0);
        (await context.Users.CountAsync()).ShouldBe(0);
    }

    [Fact]
    public async Task PreOwnershipFamily_IsClaimedByItsSignedInMember()
    {
        using var context = TestContext.Create();
        var familyId = Guid.NewGuid();
        var accountId = Guid.NewGuid();
        var categoryId = Guid.NewGuid();
        var placeholder = OwnerClaim.PlaceholderPrefix + familyId;

        // the shape the migration leaves behind: one family, everybody owned by the placeholder
        context.Families.Add(new Family { Id = familyId, OwnerId = placeholder, Name = "Our family" });
        context.Users.Add(new User
        {
            Id = Guid.NewGuid(),
            FamilyId = familyId,
            OwnerId = placeholder,
            Email = "anna@example.com",
            DisplayName = "Anna"
        });
        context.Accounts.Add(new Account
        {
            Id = accountId,
            FamilyId = familyId,
            OwnerId = placeholder,
            Name = "Checking",
            Type = AccountType.Checking,
            Currency = "USD"
        });
        context.Categories.Add(new Category
        {
            Id = categoryId,
            OwnerId = placeholder,
            Name = "Groceries",
            Type = TransactionType.Expense,
            HexColor = "#FF0000"
        });
        context.Transactions.Add(new Transaction
        {
            Id = Guid.NewGuid(),
            OwnerId = placeholder,
            AccountId = accountId,
            CategoryId = categoryId,
            Amount = 10m,
            Date = DateTime.UtcNow,
            Description = "Bread",
            Type = TransactionType.Expense
        });
        await context.SaveChangesAsync(CancellationToken.None);

        var resolved = await Resolver(context).ResolveFamilyIdAsync(CancellationToken.None);

        resolved.Value.ShouldBe(familyId);

        context.ChangeTracker.Clear();
        (await context.Families.SingleAsync()).OwnerId.ShouldBe(Caller);
        var member = await context.Users.SingleAsync();
        member.OwnerId.ShouldBe(Caller);
        member.KeycloakSubject.ShouldBe(Caller);
        (await context.Accounts.SingleAsync()).OwnerId.ShouldBe(Caller);
        (await context.Categories.SingleAsync()).OwnerId.ShouldBe(Caller);
        (await context.Transactions.SingleAsync()).OwnerId.ShouldBe(Caller);
    }

    [Fact]
    public async Task PreOwnershipFamily_IsNotClaimedByAStranger()
    {
        using var context = TestContext.Create();
        var familyId = Guid.NewGuid();
        var placeholder = OwnerClaim.PlaceholderPrefix + familyId;
        context.Families.Add(new Family { Id = familyId, OwnerId = placeholder, Name = "Our family" });
        context.Users.Add(new User
        {
            Id = Guid.NewGuid(),
            FamilyId = familyId,
            OwnerId = placeholder,
            Email = "anna@example.com",
            DisplayName = "Anna"
        });
        await context.SaveChangesAsync(CancellationToken.None);

        var stranger = new FamilyResolver(context, context, context, context,
            new StubUserAccessor(new CurrentUser(null, "stranger", "stranger@example.com", "Stranger")),
            OwnerAccessorStub.SignedIn("stranger"));
        var resolved = await stranger.ResolveFamilyIdAsync(CancellationToken.None);

        resolved.Value.ShouldNotBe(familyId);
        context.ChangeTracker.Clear();
        (await context.Families.SingleAsync(f => f.Id == familyId)).OwnerId.ShouldBe(placeholder);
    }

    private sealed class StubUserAccessor(CurrentUser user) : ICurrentUserAccessor
    {
        public CurrentUser Get() => user;
    }
}
