using MediatR;
using EcoCast.Application.Common.Interfaces;
using EcoCast.Application.Features.Authentication.Commands;
using EcoCast.Application.Features.Authentication.DTOs;
using EcoCast.Domain.Entities;
using EcoCast.Shared.Exceptions;

namespace EcoCast.Application.Features.Authentication.Handlers;

public sealed class RegisterUserCommandHandler(
    IIdentityStore identityStore,
    IPasswordHasher passwordHasher,
    IJwtTokenService jwtTokenService)
    : IRequestHandler<RegisterUserCommand, AuthenticationResponse>
{
    public async Task<AuthenticationResponse> Handle(
        RegisterUserCommand command,
        CancellationToken cancellationToken)
    {
        var email = Normalize(command.Request.Email);
        var username = Normalize(command.Request.Username);

        if (await identityStore.EmailExistsAsync(email, cancellationToken))
        {
            throw new ConflictException("An account with this email already exists.");
        }

        if (await identityStore.UsernameExistsAsync(username, cancellationToken))
        {
            throw new ConflictException("An account with this username already exists.");
        }

        var user = new User(email, username, passwordHasher.Hash(command.Request.Password));
        var profile = new Profile(user.Id, command.Request.DisplayName.Trim());
        var listenerRole = await identityStore.FindRoleByNameAsync("Listener", cancellationToken)
            ?? throw new InvalidOperationException("The default Listener role has not been seeded.");

        await identityStore.AddUserAsync(user, cancellationToken);
        await identityStore.AddProfileAsync(profile, cancellationToken);
        await identityStore.AddUserRoleAsync(new UserRole(user.Id, listenerRole.Id), cancellationToken);

        IReadOnlyCollection<string> roles = [listenerRole.Name];
        var tokens = await jwtTokenService.CreateTokensAsync(user, roles, cancellationToken);
        await identityStore.AddRefreshTokenAsync(
            new RefreshToken(user.Id, tokens.RefreshToken, tokens.RefreshTokenExpiresAt),
            cancellationToken);
        await identityStore.SaveChangesAsync(cancellationToken);
        return ToResponse(user, roles, tokens);
    }

    private static string Normalize(string value) => value.Trim().ToUpperInvariant();

    private static AuthenticationResponse ToResponse(User user, IReadOnlyCollection<string> roles, TokenResult tokens) =>
        new(user.Id, user.Email, user.Username, roles, tokens.AccessToken, tokens.RefreshToken, tokens.AccessTokenExpiresAt, tokens.RefreshTokenExpiresAt);
}
