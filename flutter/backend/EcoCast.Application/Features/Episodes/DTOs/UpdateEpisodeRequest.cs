namespace EcoCast.Application.Features.Episodes.DTOs;

public sealed record UpdateEpisodeRequest(
    string Title,
    string? Description,
    int EpisodeNumber,
    int SeasonNumber,
    TimeSpan Duration,
    string AudioUrl,
    string? ThumbnailUrl,
    string Status);
