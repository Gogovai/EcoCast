namespace EcoCast.Application.Features.Episodes.DTOs;

public sealed record CreateEpisodeRequest(
    Guid PodcastId,
    string Title,
    string? Description,
    int EpisodeNumber,
    int SeasonNumber,
    TimeSpan Duration,
    string AudioUrl,
    string? ThumbnailUrl,
    string Status);
