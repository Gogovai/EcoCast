namespace EcoCast.Application.Features.Episodes.DTOs;

public sealed record EpisodeResponse(
    Guid Id,
    Guid PodcastId,
    string Title,
    string? Description,
    int EpisodeNumber,
    int SeasonNumber,
    TimeSpan Duration,
    string AudioUrl,
    string? ThumbnailUrl,
    DateTimeOffset? PublishedAt,
    string Status,
    long PlayCount,
    bool IsPublished,
    DateTimeOffset CreatedAt,
    DateTimeOffset? UpdatedAt);
