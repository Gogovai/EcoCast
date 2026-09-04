namespace EcoCast.Domain.Entities;

public sealed class LiveRoom : BaseEntity
{
    private LiveRoom()
    {
    }

    public LiveRoom(
        Guid hostCreatorId,
        string title,
        string? description,
        string category,
        string language,
        string? coverImageUrl,
        string status,
        bool isRecording = false,
        bool saveAsPodcast = false)
    {
        HostCreatorId = hostCreatorId;
        Title = title;
        Description = description;
        Category = category;
        Language = language;
        CoverImageUrl = coverImageUrl;
        Status = status;
        IsRecording = isRecording;
        SaveAsPodcast = saveAsPodcast;
    }

    public Guid HostCreatorId { get; private set; }
    public string Title { get; private set; } = string.Empty;
    public string? Description { get; private set; }
    public string Category { get; private set; } = string.Empty;
    public string Language { get; private set; } = string.Empty;
    public string? CoverImageUrl { get; private set; }
    public string Status { get; private set; } = "scheduled";
    public bool IsRecording { get; private set; }
    public bool SaveAsPodcast { get; private set; }
    public int ListenerCount { get; private set; }
    public int ReactionCount { get; private set; }
    public int GiftCount { get; private set; }
    public int SpeakerCount { get; private set; }
    public DateTimeOffset? StartedAt { get; private set; }
    public DateTimeOffset? EndedAt { get; private set; }

    public User Host { get; private set; } = null!;
    public ICollection<LiveRoomMember> Members { get; private set; } = new List<LiveRoomMember>();
    public ICollection<LiveRoomMessage> Messages { get; private set; } = new List<LiveRoomMessage>();

    public void Start()
    {
        Status = "live";
        StartedAt = DateTimeOffset.UtcNow;
        UpdatedAt = DateTimeOffset.UtcNow;
    }

    public void End()
    {
        Status = "ended";
        EndedAt = DateTimeOffset.UtcNow;
        UpdatedAt = DateTimeOffset.UtcNow;
    }

    public void UpdateCounts(int listeners, int speakers)
    {
        ListenerCount = listeners;
        SpeakerCount = speakers;
        UpdatedAt = DateTimeOffset.UtcNow;
    }

    public void UpdateCoverImage(string? coverImageUrl)
    {
        CoverImageUrl = coverImageUrl;
        UpdatedAt = DateTimeOffset.UtcNow;
    }
}
