namespace EcoCast.Application.Features.Podcasts.DTOs;

public sealed record UpdatePodcastRequest(
    string Title,
    string? Description,
    string Category,
    string Language,
    string? Country,
    string? CoverImageUrl,
    string? BannerImageUrl,
    bool IsPublic);
