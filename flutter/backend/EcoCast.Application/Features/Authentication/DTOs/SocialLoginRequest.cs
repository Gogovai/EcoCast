namespace EcoCast.Application.Features.Authentication.DTOs;

public sealed record SocialLoginRequest(string Provider, string IdToken, string? DisplayName);
