using Mediator;
using AfinApp.Data.Shared;

namespace AfinApp.ApiService.Features.Users.Requests;

public interface IUserRequest
{
    string DisplayName { get; }
    string? Email { get; }
}

public record CreateUserRequest(string DisplayName, string? Email = null)
    : IUserRequest, IRequest<Result<UserResponse>>;

public record GetAllUsersRequest : IRequest<IEnumerable<UserResponse>>;

public record DeleteUserRequest(Guid Id) : IRequest<Result<bool>>;
