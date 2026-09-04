namespace EcoCast.Application.Common.Models;

public sealed record SocialIdentity(
    string Provider,
    string Subject,
    string Email,
    string? DisplayName);
