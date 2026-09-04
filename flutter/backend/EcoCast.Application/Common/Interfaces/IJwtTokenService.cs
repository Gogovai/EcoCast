using EcoCast.Domain.Entities;

namespace EcoCast.Application.Common.Interfaces;

public interface IJwtTokenService
{
    Task<TokenResult> CreateTokensAsync(User user, IReadOnlyCollection<string> roles, CancellationToken cancellationToken = default);
}

public sealed record TokenResult(string AccessToken, string RefreshToken, DateTimeOffset AccessTokenExpiresAt, DateTimeOffset RefreshTokenExpiresAt);
