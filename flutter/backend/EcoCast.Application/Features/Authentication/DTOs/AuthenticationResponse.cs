namespace EcoCast.Application.Features.Authentication.DTOs;

public sealed record AuthenticationResponse(
    Guid UserId,
    string Email,
    string Username,
    IReadOnlyCollection<string> Roles,
    string AccessToken,
    string RefreshToken,
    DateTimeOffset AccessTokenExpiresAt,
    DateTimeOffset RefreshTokenExpiresAt);
