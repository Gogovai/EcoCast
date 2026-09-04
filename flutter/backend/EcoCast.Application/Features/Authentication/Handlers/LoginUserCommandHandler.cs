using MediatR;
using EcoCast.Application.Common.Interfaces;
using EcoCast.Application.Features.Authentication.Commands;
using EcoCast.Application.Features.Authentication.DTOs;
using EcoCast.Domain.Entities;
using EcoCast.Shared.Exceptions;

namespace EcoCast.Application.Features.Authentication.Handlers;

public sealed class LoginUserCommandHandler(
    IIdentityStore identityStore,
    IPasswordHasher passwordHasher,
    IJwtTokenService jwtTokenService)
    : IRequestHandler<LoginUserCommand, AuthenticationResponse>
{
    public async Task<AuthenticationResponse> Handle(
        LoginUserCommand command,
        CancellationToken cancellationToken)
    {
        var email = command.Request.Email.Trim().ToUpperInvariant();
        var user = await identityStore.FindUserByEmailAsync(email, cancellationToken);
        if (user is null || !user.IsActive || !passwordHasher.Verify(command.Request.Password, user.PasswordHash))
        {
            throw new UnauthorizedAccessException("Invalid email or password.");
        }

        var roles = await identityStore.GetRoleNamesAsync(user.Id, cancellationToken);
        var tokens = await jwtTokenService.CreateTokensAsync(user, roles, cancellationToken);
        await identityStore.AddRefreshTokenAsync(
            new RefreshToken(user.Id, tokens.RefreshToken, tokens.RefreshTokenExpiresAt),
            cancellationToken);
        await identityStore.SaveChangesAsync(cancellationToken);
        return new AuthenticationResponse(user.Id, user.Email, user.Username, roles, tokens.AccessToken, tokens.RefreshToken, tokens.AccessTokenExpiresAt, tokens.RefreshTokenExpiresAt);
    }
}
