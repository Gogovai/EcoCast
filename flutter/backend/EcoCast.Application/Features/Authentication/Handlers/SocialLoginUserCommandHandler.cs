using MediatR;
using System.Security.Cryptography;
using System.Text;
using EcoCast.Application.Common.Interfaces;
using EcoCast.Application.Common.Models;
using EcoCast.Application.Features.Authentication.Commands;
using EcoCast.Application.Features.Authentication.DTOs;
using EcoCast.Domain.Entities;

namespace EcoCast.Application.Features.Authentication.Handlers;

public sealed class SocialLoginUserCommandHandler(
    IIdentityStore identityStore,
    ISocialLoginService socialLoginService,
    IPasswordHasher passwordHasher,
    IJwtTokenService jwtTokenService)
    : IRequestHandler<SocialLoginUserCommand, AuthenticationResponse>
{
    public async Task<AuthenticationResponse> Handle(
        SocialLoginUserCommand command,
        CancellationToken cancellationToken)
    {
        var identity = await socialLoginService.VerifyAsync(
            command.Request.Provider,
            command.Request.IdToken,
            cancellationToken);

        var normalizedEmail = identity.Email.Trim().ToUpperInvariant();
        var user = await identityStore.FindUserByEmailAsync(normalizedEmail, cancellationToken);
        if (user is null)
        {
            user = await CreateUserAsync(identity, command.Request.DisplayName, cancellationToken);
        }
        else if (!user.IsActive)
        {
            throw new UnauthorizedAccessException("This account is inactive.");
        }

        var roles = await identityStore.GetRoleNamesAsync(user.Id, cancellationToken);
        var tokens = await jwtTokenService.CreateTokensAsync(user, roles, cancellationToken);
        await identityStore.AddRefreshTokenAsync(
            new RefreshToken(user.Id, tokens.RefreshToken, tokens.RefreshTokenExpiresAt),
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

    private async Task<User> CreateUserAsync(
        SocialIdentity identity,
        string? requestedDisplayName,
        CancellationToken cancellationToken)
    {
        var username = await CreateUniqueUsernameAsync(identity.Email, cancellationToken);
        var displayName = string.IsNullOrWhiteSpace(requestedDisplayName)
            ? DefaultDisplayName(identity.Email)
            : requestedDisplayName.Trim();

        // Social accounts cannot sign in with a password; the random hash is unusable.
        var passwordHash = passwordHasher.Hash(Convert.ToBase64String(RandomNumberGenerator.GetBytes(32)));
        var user = new User(identity.Email.Trim().ToUpperInvariant(), username, passwordHash);
        var profile = new Profile(user.Id, displayName);
        var listenerRole = await identityStore.FindRoleByNameAsync("Listener", cancellationToken)
            ?? throw new InvalidOperationException("The default Listener role has not been seeded.");

        await identityStore.AddUserAsync(user, cancellationToken);
        await identityStore.AddProfileAsync(profile, cancellationToken);
        await identityStore.AddUserRoleAsync(new UserRole(user.Id, listenerRole.Id), cancellationToken);
        return user;
    }

    private async Task<string> CreateUniqueUsernameAsync(string email, CancellationToken cancellationToken)
    {
        var baseName = SanitizeUsername(email.Split('@')[0]);
        if (baseName.Length < 3)
        {
            baseName = "user" + baseName;
        }
        if (baseName.Length > 24)
        {
            baseName = baseName[..24];
        }

        // Usernames are stored normalized (upper case), matching the register flow.
        var candidate = baseName;
        for (var attempt = 0; attempt < 10; attempt++)
        {
            var normalized = candidate.ToUpperInvariant();
            if (!await identityStore.UsernameExistsAsync(normalized, cancellationToken))
            {
                return normalized;
            }
            candidate = $"{baseName}{RandomNumberGenerator.GetInt32(1000, 9999)}";
        }
        return $"{baseName}{RandomNumberGenerator.GetInt32(1000, 9999)}".ToUpperInvariant();
    }

    private static string SanitizeUsername(string value)
    {
        var builder = new StringBuilder();
        foreach (var character in value)
        {
            if (char.IsAsciiLetterOrDigit(character) || character == '_')
            {
                builder.Append(character);
            }
            else if (character is ' ' or '.' or '-' or '+')
            {
                builder.Append('_');
            }
        }
        return builder.ToString();
    }

    private static string DefaultDisplayName(string email)
    {
        var local = email.Split('@')[0];
        return string.IsNullOrWhiteSpace(local) ? "New Listener" : local;
    }
}
