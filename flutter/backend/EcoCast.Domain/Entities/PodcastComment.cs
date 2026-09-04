namespace EcoCast.Domain.Entities;

public sealed class PodcastComment : BaseEntity
{
    private PodcastComment()
    {
    }

    public PodcastComment(Guid podcastId, Guid userId, string text)
    {
        PodcastId = podcastId;
        UserId = userId;
        Text = text.Trim();
    }

    public Guid PodcastId { get; private set; }
    public Guid UserId { get; private set; }
    public string Text { get; private set; } = string.Empty;

    public Podcast Podcast { get; private set; } = null!;
}
