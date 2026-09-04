namespace EcoCast.Domain.Entities;

public sealed class LiveRoomAnalytics
{
    private LiveRoomAnalytics()
    {
    }

    public LiveRoomAnalytics(Guid roomId)
    {
        RoomId = roomId;
    }

    public Guid RoomId { get; private set; }
    public int PeakListeners { get; private set; }
    public int CurrentListeners { get; private set; }
    public int TotalReactions { get; private set; }
    public int TotalMessages { get; private set; }
    public int TotalShares { get; private set; }
    public int NewFollowers { get; private set; }
    public double AverageWatchTime { get; private set; }
    public double RoomDuration { get; private set; }
    public double EngagementScore { get; private set; }
    public DateTimeOffset UpdatedAt { get; private set; } = DateTimeOffset.UtcNow;

    public LiveRoom Room { get; private set; } = null!;

    public void UpdateMetrics(int peakListeners, int currentListeners, int totalReactions, int totalMessages, int totalShares, int newFollowers, double averageWatchTime, double roomDuration, double engagementScore)
    {
        PeakListeners = peakListeners;
        CurrentListeners = currentListeners;
        TotalReactions = totalReactions;
        TotalMessages = totalMessages;
        TotalShares = totalShares;
        NewFollowers = newFollowers;
        AverageWatchTime = averageWatchTime;
        RoomDuration = roomDuration;
        EngagementScore = engagementScore;
        UpdatedAt = DateTimeOffset.UtcNow;
    }
}
