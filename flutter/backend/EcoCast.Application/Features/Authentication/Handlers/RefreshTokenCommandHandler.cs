using MediatR;
using EcoCast.Application.Common.Interfaces;
using EcoCast.Application.Features.Authentication.Commands;
using EcoCast.Application.Features.Authentication.DTOs;
using EcoCast.Domain.Entities;

namespace EcoCast.Application.Features.Authentication.Handlers;

public sealed class RefreshTokenCommandHandler(
    IIdentityStore identityStore,
    IJwtTokenService jwtTokenService)
    : IRequestHandler<RefreshTokenCommand, AuthenticationResponse>
{
    public async Task<AuthenticationResponse> Handle(
        RefreshTokenCommand command,
        CancellationToken cancellationToken)
    {
        var existingToken = await identityStore.FindRefreshTokenAsync(
            command.Request.RefreshToken,
            cancellationToken);
        var user = existingToken is null
            ? null
            : await identityStore.FindUserByIdAsync(existingToken.UserId, cancellationToken);
        if (existingToken is null || user is null || !existingToken.IsActive(DateTimeOffset.UtcNow) || !user.IsActive)
        {
            throw new UnauthorizedAccessException("The refresh token is invalid or expired.");
        }

        var roles = await identityStore.GetRoleNamesAsync(existingToken.UserId, cancellationToken);
        var tokens = await jwtTokenService.CreateTokensAsync(user, roles, cancellationToken);
        var now = DateTimeOffset.UtcNow;
        await identityStore.RevokeRefreshTokenAsync(existingToken, now, cancellationToken);
        await identityStore.AddRefreshTokenAsync(
            new RefreshToken(existingToken.UserId, tokens.RefreshToken, tokens.RefreshTokenExpiresAt),
            cancellationToken);
        await identityStore.SaveChangesAsync(cancellationToken);

        return new AuthenticationResponse(
            user.Id,
            user.Email,
            user.Username,
            roles,
            tokens.AccessToken,
            tokens.RefreshToken,
            tokens.AccessTokenExpiresAt,
            tokens.RefreshTokenExpiresAt);
    }
}
