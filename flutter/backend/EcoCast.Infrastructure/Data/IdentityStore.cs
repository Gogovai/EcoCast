using Microsoft.EntityFrameworkCore;
using EcoCast.Application.Common.Interfaces;
using EcoCast.Domain.Entities;

namespace EcoCast.Infrastructure.Data;

public sealed class IdentityStore(EcoCastDbContext dbContext) : IIdentityStore
{
    public Task<bool> EmailExistsAsync(string normalizedEmail, CancellationToken cancellationToken = default) =>
        dbContext.Users.AnyAsync(user => user.Email == normalizedEmail, cancellationToken);

    public Task<bool> UsernameExistsAsync(string normalizedUsername, CancellationToken cancellationToken = default) =>
        dbContext.Users.AnyAsync(user => user.Username == normalizedUsername, cancellationToken);

    public Task<User?> FindUserByEmailAsync(string normalizedEmail, CancellationToken cancellationToken = default) =>
        dbContext.Users.SingleOrDefaultAsync(user => user.Email == normalizedEmail, cancellationToken);

    public Task<User?> FindUserByIdAsync(Guid userId, CancellationToken cancellationToken = default) =>
        dbContext.Users
            .Include(user => user.Profile)
            .SingleOrDefaultAsync(user => user.Id == userId, cancellationToken);

    public Task<RefreshToken?> FindRefreshTokenAsync(string token, CancellationToken cancellationToken = default) =>
        dbContext.RefreshTokens
            .Include(refreshToken => refreshToken.User)
            .SingleOrDefaultAsync(refreshToken => refreshToken.Token == token, cancellationToken);

    public async Task<IReadOnlyCollection<string>> GetRoleNamesAsync(Guid userId, CancellationToken cancellationToken = default) =>
        await dbContext.UserRoles
            .Where(userRole => userRole.UserId == userId)
            .Select(userRole => userRole.Role.Name)
            .ToArrayAsync(cancellationToken);

    public Task<Role?> FindRoleByNameAsync(string name, CancellationToken cancellationToken = default) =>
        dbContext.Roles.SingleOrDefaultAsync(role => role.Name == name, cancellationToken);

    public Task AddUserAsync(User user, CancellationToken cancellationToken = default)
    {
        dbContext.Users.Add(user);
        return Task.CompletedTask;
    }

    public Task AddProfileAsync(Profile profile, CancellationToken cancellationToken = default)
    {
        dbContext.Profiles.Add(profile);
        return Task.CompletedTask;
    }

    public Task AddUserRoleAsync(UserRole userRole, CancellationToken cancellationToken = default)
    {
        dbContext.UserRoles.Add(userRole);
        return Task.CompletedTask;
    }

    public Task AddRefreshTokenAsync(RefreshToken refreshToken, CancellationToken cancellationToken = default)
    {
        dbContext.RefreshTokens.Add(refreshToken);
        return Task.CompletedTask;
    }

    public Task RevokeRefreshTokenAsync(RefreshToken refreshToken, DateTimeOffset revokedAt, CancellationToken cancellationToken = default)
    {
        refreshToken.Revoke(revokedAt);
        dbContext.RefreshTokens.Update(refreshToken);
        return Task.CompletedTask;
    }

    public Task SaveChangesAsync(CancellationToken cancellationToken = default) =>
        dbContext.SaveChangesAsync(cancellationToken);
}
