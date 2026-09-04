using EcoCast.Application.Common.Interfaces;
using EcoCast.Application.Common.Models;
using EcoCast.Application.Features.Authentication.Commands;
using EcoCast.Application.Features.Authentication.DTOs;
using EcoCast.Application.Features.Authentication.Handlers;
using EcoCast.Application.Features.Authentication.Validators;
using EcoCast.Application.Features.Users.Handlers;
using EcoCast.Application.Features.Users.Queries;
using EcoCast.Domain.Entities;
using EcoCast.Infrastructure.Data.Configurations;
using EcoCast.Infrastructure.Security;
using EcoCast.Shared.Exceptions;
using Xunit;

namespace EcoCast.Tests.Application;

public sealed class IdentityTests
{
    [Fact]
    public async Task Register_user_success()
    {
        var store = new FakeIdentityStore();
        var handler = CreateRegisterHandler(store);

        var result = await handler.Handle(
            new RegisterUserCommand(new RegisterRequest("person@example.com", "listener", "StrongPass1", "Person")),
            CancellationToken.None);

        Assert.Equal("PERSON@EXAMPLE.COM", result.Email);
        Assert.Equal("LISTENER", result.Username);
        Assert.Contains("Listener", result.Roles);
        Assert.Single(store.Users);
        Assert.Single(store.Profiles);
        Assert.Single(store.UserRoles);
        Assert.Single(store.RefreshTokens);
    }

    [Fact]
    public async Task Register_user_rejects_duplicate_email()
    {
        var store = new FakeIdentityStore();
        store.Users.Add(new User("PERSON@EXAMPLE.COM", "EXISTING", "hash"));
        var handler = CreateRegisterHandler(store);

        await Assert.ThrowsAsync<ConflictException>(() => handler.Handle(
            new RegisterUserCommand(new RegisterRequest("person@example.com", "listener", "StrongPass1", "Person")),
            CancellationToken.None));
    }

    [Fact]
    public async Task Register_validator_rejects_invalid_password()
    {
        var validator = new RegisterValidator();
        var result = await validator.ValidateAsync(new RegisterUserCommand(
            new RegisterRequest("person@example.com", "listener", "weak", "Person")));

        Assert.False(result.IsValid);
        Assert.Contains(result.Errors, error => error.PropertyName.Contains("Password"));
    }

    [Fact]
    public async Task Login_success()
    {
        var passwordHasher = new PasswordHasher();
        var user = new User("PERSON@EXAMPLE.COM", "LISTENER", passwordHasher.Hash("StrongPass1"));
        var store = new FakeIdentityStore();
        store.Users.Add(user);
        store.UserRoles.Add(new UserRole(user.Id, store.Roles[0].Id));
        var handler = new LoginUserCommandHandler(store, passwordHasher, new StaticTokenService());

        var result = await handler.Handle(
            new LoginUserCommand(new LoginRequest("person@example.com", "StrongPass1")),
            CancellationToken.None);

        Assert.Equal(user.Id, result.UserId);
        Assert.Equal("access-token", result.AccessToken);
        Assert.Single(store.RefreshTokens);
    }

    [Fact]
    public async Task Login_rejects_invalid_credentials()
    {
        var passwordHasher = new PasswordHasher();
        var user = new User("PERSON@EXAMPLE.COM", "LISTENER", passwordHasher.Hash("StrongPass1"));
        var store = new FakeIdentityStore();
        store.Users.Add(user);
        var handler = new LoginUserCommandHandler(store, passwordHasher, new StaticTokenService());

        await Assert.ThrowsAsync<UnauthorizedAccessException>(() => handler.Handle(
            new LoginUserCommand(new LoginRequest("person@example.com", "WrongPass1")),
            CancellationToken.None));
    }

    [Fact]
    public async Task Logout_revokes_owned_refresh_token()
    {
        var store = new FakeIdentityStore();
        var user = new User("PERSON@EXAMPLE.COM", "LISTENER", "hash");
        var token = new RefreshToken(user.Id, "refresh-token", DateTimeOffset.UtcNow.AddDays(1));
        store.Users.Add(user);
        store.RefreshTokens.Add(token);
        var handler = new LogoutUserCommandHandler(store);

        await handler.Handle(
            new LogoutUserCommand(user.Id, new LogoutRequest("refresh-token")),
            CancellationToken.None);

        Assert.False(token.IsActive(DateTimeOffset.UtcNow));
    }

    [Fact]
    public async Task Refresh_rotates_refresh_token()
    {
        var store = new FakeIdentityStore();
        var user = new User("PERSON@EXAMPLE.COM", "LISTENER", "hash");
        var oldToken = new RefreshToken(user.Id, "old-refresh-token", DateTimeOffset.UtcNow.AddDays(1));
        store.Users.Add(user);
        store.RefreshTokens.Add(oldToken);
        store.UserRoles.Add(new UserRole(user.Id, store.Roles[0].Id));
        var handler = new RefreshTokenCommandHandler(store, new StaticTokenService());

        var result = await handler.Handle(
            new RefreshTokenCommand(new RefreshTokenRequest("old-refresh-token")),
            CancellationToken.None);

        Assert.Equal("refresh-token", result.RefreshToken);
        Assert.False(oldToken.IsActive(DateTimeOffset.UtcNow));
        Assert.Contains(store.RefreshTokens, token => token.Token == "refresh-token" && token.IsActive(DateTimeOffset.UtcNow));
    }

    [Fact]
    public async Task Social_login_creates_user_when_email_is_new()
    {
        var store = new FakeIdentityStore();
        var handler = new SocialLoginUserCommandHandler(
            store, new FakeSocialLoginService(), new PasswordHasher(), new StaticTokenService());

        var result = await handler.Handle(
            new SocialLoginUserCommand(new SocialLoginRequest("google", "google-id-token", "Jane Doe")),
            CancellationToken.None);

        Assert.Equal("JANE@GMAIL.COM", result.Email);
        Assert.Single(store.Users);
        Assert.Single(store.Profiles);
        Assert.Single(store.UserRoles);
        Assert.Contains("Listener", result.Roles);
        Assert.Equal("Jane Doe", store.Profiles[0].DisplayName);
    }

    [Fact]
    public async Task Social_login_uses_generated_username_when_email_local_part_is_taken()
    {
        var store = new FakeIdentityStore();
        // Another user already owns the username that the new social email would derive.
        store.Users.Add(new User("OTHER@GMAIL.COM", "JANE", "hash"));
        var handler = new SocialLoginUserCommandHandler(
            store, new FakeSocialLoginService(), new PasswordHasher(), new StaticTokenService());

        var result = await handler.Handle(
            new SocialLoginUserCommand(new SocialLoginRequest("google", "google-id-token", null)),
            CancellationToken.None);

        Assert.Equal("JANE@GMAIL.COM", result.Email);
        Assert.StartsWith("JANE", result.Username);
        Assert.NotEqual("JANE", result.Username);
        Assert.Equal(2, store.Users.Count);
    }

    [Fact]
    public async Task Social_login_logs_in_existing_user_by_email()
    {
        var store = new FakeIdentityStore();
        var user = new User("JANE@GMAIL.COM", "JANE", "hash");
        store.Users.Add(user);
        store.UserRoles.Add(new UserRole(user.Id, store.Roles[0].Id));
        var handler = new SocialLoginUserCommandHandler(
            store, new FakeSocialLoginService(), new PasswordHasher(), new StaticTokenService());

        var result = await handler.Handle(
            new SocialLoginUserCommand(new SocialLoginRequest("apple", "apple-identity-token", null)),
            CancellationToken.None);

        Assert.Equal(user.Id, result.UserId);
        Assert.Single(store.Users);
        Assert.Single(store.RefreshTokens);
    }

    [Fact]
    public async Task Social_login_validator_rejects_unknown_provider()
    {
        var validator = new SocialLoginValidator();
        var result = await validator.ValidateAsync(new SocialLoginUserCommand(
            new SocialLoginRequest("facebook", "token", null)));

        Assert.False(result.IsValid);
        Assert.Contains(result.Errors, error => error.PropertyName.Contains("Provider"));
    }

    [Fact]
    public async Task Current_user_returns_roles_and_profile()
    {
        var store = new FakeIdentityStore();
        var user = new User("PERSON@EXAMPLE.COM", "LISTENER", "hash");
        user.AttachProfile(new Profile(user.Id, "Person"));
        store.Users.Add(user);
        store.UserRoles.Add(new UserRole(user.Id, store.Roles[0].Id));
        var handler = new GetCurrentUserQueryHandler(store);

        var result = await handler.Handle(new GetCurrentUserQuery(user.Id), CancellationToken.None);

        Assert.Equal(user.Id, result.Id);
        Assert.Equal("Person", result.Profile.DisplayName);
        Assert.Contains("Listener", result.Roles);
    }

    private static RegisterUserCommandHandler CreateRegisterHandler(FakeIdentityStore store) =>
        new(store, new PasswordHasher(), new StaticTokenService());

    private sealed class FakeSocialLoginService : ISocialLoginService
    {
        public Task<SocialIdentity> VerifyAsync(string provider, string idToken, CancellationToken cancellationToken = default) =>
            Task.FromResult(new SocialIdentity(provider, "sub-123", "jane@gmail.com", "Jane Doe"));
    }

    private sealed class StaticTokenService : IJwtTokenService
    {
        public Task<TokenResult> CreateTokensAsync(User user, IReadOnlyCollection<string> roles, CancellationToken cancellationToken = default) =>
            Task.FromResult(new TokenResult("access-token", "refresh-token", DateTimeOffset.UtcNow.AddMinutes(15), DateTimeOffset.UtcNow.AddDays(30)));
    }

    private sealed class FakeIdentityStore : IIdentityStore
    {
        public List<User> Users { get; } = [];
        public List<Profile> Profiles { get; } = [];
        public List<UserRole> UserRoles { get; } = [];
        public List<RefreshToken> RefreshTokens { get; } = [];
        public List<Role> Roles { get; } = [new Role("Listener")];

        public Task<bool> EmailExistsAsync(string normalizedEmail, CancellationToken cancellationToken = default) =>
            Task.FromResult(Users.Any(user => user.Email == normalizedEmail));

        public Task<bool> UsernameExistsAsync(string normalizedUsername, CancellationToken cancellationToken = default) =>
            Task.FromResult(Users.Any(user => user.Username == normalizedUsername));

        public Task<User?> FindUserByEmailAsync(string normalizedEmail, CancellationToken cancellationToken = default) =>
            Task.FromResult(Users.SingleOrDefault(user => user.Email == normalizedEmail));

        public Task<User?> FindUserByIdAsync(Guid userId, CancellationToken cancellationToken = default) =>
            Task.FromResult(Users.SingleOrDefault(user => user.Id == userId));

        public Task<RefreshToken?> FindRefreshTokenAsync(string token, CancellationToken cancellationToken = default) =>
            Task.FromResult(RefreshTokens.SingleOrDefault(refreshToken => refreshToken.Token == token));

        public Task<IReadOnlyCollection<string>> GetRoleNamesAsync(Guid userId, CancellationToken cancellationToken = default) =>
            Task.FromResult<IReadOnlyCollection<string>>(UserRoles
                .Where(userRole => userRole.UserId == userId)
                .Select(userRole => Roles.Single(role => role.Id == userRole.RoleId).Name)
                .ToArray());

        public Task<Role?> FindRoleByNameAsync(string name, CancellationToken cancellationToken = default) =>
            Task.FromResult(Roles.SingleOrDefault(role => role.Name == name));

        public Task AddUserAsync(User user, CancellationToken cancellationToken = default)
        {
            Users.Add(user);
            return Task.CompletedTask;
        }

        public Task AddProfileAsync(Profile profile, CancellationToken cancellationToken = default)
        {
            Profiles.Add(profile);
            return Task.CompletedTask;
        }

        public Task AddUserRoleAsync(UserRole userRole, CancellationToken cancellationToken = default)
        {
            UserRoles.Add(userRole);
            return Task.CompletedTask;
        }

        public Task AddRefreshTokenAsync(RefreshToken refreshToken, CancellationToken cancellationToken = default)
        {
            RefreshTokens.Add(refreshToken);
            return Task.CompletedTask;
        }

        public Task RevokeRefreshTokenAsync(RefreshToken refreshToken, DateTimeOffset revokedAt, CancellationToken cancellationToken = default)
        {
            refreshToken.Revoke(revokedAt);
            return Task.CompletedTask;
        }

        public Task SaveChangesAsync(CancellationToken cancellationToken = default) => Task.CompletedTask;
    }
}
