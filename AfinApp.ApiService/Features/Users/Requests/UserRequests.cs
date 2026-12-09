using Mediator;
using AfinApp.Data.Shared;

namespace AfinApp.ApiService.Features.Users.Requests;

public interface IUserRequest
{
    string DisplayName { get; }
    string? Email { get; }
}

/// <param name="Id">
/// Optional id the client already stamped on the records it wants to attribute to this member.
/// The CLI mints an id per payee name while importing offline, writes it onto every transaction
/// it creates, and only later gets to push both — so the member has to keep that id, or every
/// transaction referring to it is rejected as "The family member does not belong to your family".
/// Ignored when a member with that id already exists.
/// </param>
public record CreateUserRequest(string DisplayName, string? Email = null, Guid? Id = null)
    : IUserRequest, IRequest<Result<UserResponse>>;

public record GetAllUsersRequest : IRequest<IEnumerable<UserResponse>>;

public record DeleteUserRequest(Guid Id) : IRequest<Result<bool>>;
