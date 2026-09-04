namespace EcoCast.Application.Features.Podcasts.DTOs;

public sealed record PodcastResponse(
    Guid Id,
    Guid CreatorId,
    string Title,
    string? Description,
    string Category,
    string Language,
    string? Country,
    string? CoverImageUrl,
    string? BannerImageUrl,
    bool IsPublic,
    bool IsVerified,
    int FollowersCount,
    int EpisodeCount,
    long TotalPlays,
    DateTimeOffset CreatedAt,
    DateTimeOffset? UpdatedAt);
