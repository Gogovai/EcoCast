using MediatR;
using EcoCast.Application.Common.Interfaces;
using EcoCast.Application.Features.Users.DTOs;
using EcoCast.Application.Features.Users.Queries;

namespace EcoCast.Application.Features.Users.Handlers;

public sealed class GetCurrentUserQueryHandler(IIdentityStore identityStore)
    : IRequestHandler<GetCurrentUserQuery, CurrentUserResponse>
{
    public async Task<CurrentUserResponse> Handle(
        GetCurrentUserQuery query,
        CancellationToken cancellationToken)
    {
        var user = await identityStore.FindUserByIdAsync(query.UserId, cancellationToken)
            ?? throw new UnauthorizedAccessException("The authenticated user no longer exists.");
        var roles = await identityStore.GetRoleNamesAsync(user.Id, cancellationToken);
        var profile = user.Profile
            ?? throw new InvalidOperationException("The authenticated user does not have a profile.");

        return new CurrentUserResponse(
            user.Id,
            user.Email,
            user.Username,
            roles,
            new ProfileResponse(profile.Id, profile.DisplayName, profile.AvatarUrl, profile.Bio, profile.Country, profile.Website));
    }
}
