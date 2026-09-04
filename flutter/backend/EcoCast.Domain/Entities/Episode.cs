namespace EcoCast.Domain.Entities;

public sealed class Episode : BaseEntity
{
    private Episode()
    {
    }

    public Episode(
        Guid podcastId,
        string title,
        string? description,
        int episodeNumber,
        int seasonNumber,
        TimeSpan duration,
        string audioUrl,
        string? thumbnailUrl,
        string status,
        bool isPublished)
    {
        PodcastId = podcastId;
        Title = title;
        Description = description;
        EpisodeNumber = episodeNumber;
        SeasonNumber = seasonNumber;
        Duration = duration;
        AudioUrl = audioUrl;
        ThumbnailUrl = thumbnailUrl;
        Status = status;
        IsPublished = isPublished;
    }

    public Guid PodcastId { get; private set; }
    public string Title { get; private set; } = string.Empty;
    public string? Description { get; private set; }
    public int EpisodeNumber { get; private set; }
    public int SeasonNumber { get; private set; }
    public TimeSpan Duration { get; private set; }
    public string AudioUrl { get; private set; } = string.Empty;
    public string? ThumbnailUrl { get; private set; }
    public DateTimeOffset? PublishedAt { get; private set; }
    public string Status { get; private set; } = string.Empty;
    public long PlayCount { get; private set; }
    public bool IsPublished { get; private set; }

    public Podcast Podcast { get; private set; } = null!;

    public void UpdateDetails(
        string title,
        string? description,
        int episodeNumber,
        int seasonNumber,
        TimeSpan duration,
        string audioUrl,
        string? thumbnailUrl,
        string status)
    {
        Title = title;
        Description = description;
        EpisodeNumber = episodeNumber;
        SeasonNumber = seasonNumber;
        Duration = duration;
        AudioUrl = audioUrl;
        ThumbnailUrl = thumbnailUrl;
        Status = status;
        UpdatedAt = DateTimeOffset.UtcNow;
    }

    public void Publish()
    {
        IsPublished = true;
        PublishedAt ??= DateTimeOffset.UtcNow;
        Status = "Published";
        UpdatedAt = DateTimeOffset.UtcNow;
    }
}
