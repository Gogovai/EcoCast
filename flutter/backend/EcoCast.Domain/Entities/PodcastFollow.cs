namespace EcoCast.Domain.Entities;

public sealed class PodcastFollow : BaseEntity
{
    private PodcastFollow()
    {
    }

    public PodcastFollow(Guid podcastId, Guid userId)
    {
        PodcastId = podcastId;
        UserId = userId;
    }

    public Guid PodcastId { get; private set; }
    public Guid UserId { get; private set; }

    public Podcast Podcast { get; private set; } = null!;
}
