using EcoCast.Domain.Entities;

namespace EcoCast.Domain.Interfaces;

public interface ILiveRoomRealtimeRepository
{
    Task<LiveRoomReaction> AddReactionAsync(Guid roomId, Guid userId, string reactionType, CancellationToken cancellationToken = default);
    Task<IReadOnlyList<LiveRoomReaction>> GetReactionsAsync(Guid roomId, CancellationToken cancellationToken = default);
    Task<LiveRoomAnalytics?> GetAnalyticsAsync(Guid roomId, CancellationToken cancellationToken = default);
    Task<LiveRoomAnalytics> UpsertAnalyticsAsync(Guid roomId, int peakListeners, int currentListeners, int totalReactions, int totalMessages, int totalShares, int newFollowers, double averageWatchTime, double roomDuration, double engagementScore, CancellationToken cancellationToken = default);
    Task<LiveRoomPresence> UpsertPresenceAsync(Guid roomId, Guid userId, string status, string role, CancellationToken cancellationToken = default);
    Task<IReadOnlyList<LiveRoomPresence>> GetPresenceAsync(Guid roomId, CancellationToken cancellationToken = default);
    Task SaveChangesAsync(CancellationToken cancellationToken = default);
}
