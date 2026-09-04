namespace EcoCast.Application.Features.Users.DTOs;

public sealed record CurrentUserResponse(
    Guid Id,
    string Email,
    string Username,
    IReadOnlyCollection<string> Roles,
    ProfileResponse Profile);

public sealed record ProfileResponse(
    Guid Id,
    string DisplayName,
    string? AvatarUrl,
    string? Bio,
    string? Country,
    string? Website);
