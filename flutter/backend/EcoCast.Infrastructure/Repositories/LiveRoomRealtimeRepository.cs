using Microsoft.EntityFrameworkCore;
using EcoCast.Domain.Entities;
using EcoCast.Domain.Interfaces;
using EcoCast.Infrastructure.Data;

namespace EcoCast.Infrastructure.Repositories;

public sealed class LiveRoomRealtimeRepository(EcoCastDbContext dbContext) : ILiveRoomRealtimeRepository
{
    public async Task<LiveRoomReaction> AddReactionAsync(Guid roomId, Guid userId, string reactionType, CancellationToken cancellationToken = default)
    {
        var reaction = new LiveRoomReaction(roomId, userId, reactionType);
        await dbContext.LiveRoomReactions.AddAsync(reaction, cancellationToken);
        await dbContext.SaveChangesAsync(cancellationToken);
        return reaction;
    }

    public async Task<IReadOnlyList<LiveRoomReaction>> GetReactionsAsync(Guid roomId, CancellationToken cancellationToken = default)
    {
        return await dbContext.LiveRoomReactions.AsNoTracking()
            .Where(item => item.RoomId == roomId)
            .OrderByDescending(item => item.CreatedAt)
            .Take(100)
            .ToListAsync(cancellationToken);
    }

    public async Task<LiveRoomAnalytics?> GetAnalyticsAsync(Guid roomId, CancellationToken cancellationToken = default)
    {
        return await dbContext.LiveRoomAnalytics.AsNoTracking()
            .SingleOrDefaultAsync(item => item.RoomId == roomId, cancellationToken);
    }

    public async Task<LiveRoomAnalytics> UpsertAnalyticsAsync(Guid roomId, int peakListeners, int currentListeners, int totalReactions, int totalMessages, int totalShares, int newFollowers, double averageWatchTime, double roomDuration, double engagementScore, CancellationToken cancellationToken = default)
    {
        var analytics = await dbContext.LiveRoomAnalytics.SingleOrDefaultAsync(item => item.RoomId == roomId, cancellationToken);
        if (analytics is null)
        {
            analytics = new LiveRoomAnalytics(roomId);
            dbContext.LiveRoomAnalytics.Add(analytics);
        }

        analytics.UpdateMetrics(peakListeners, currentListeners, totalReactions, totalMessages, totalShares, newFollowers, averageWatchTime, roomDuration, engagementScore);
        await dbContext.SaveChangesAsync(cancellationToken);
        return analytics;
    }

    public async Task<LiveRoomPresence> UpsertPresenceAsync(Guid roomId, Guid userId, string status, string role, CancellationToken cancellationToken = default)
    {
        var presence = await dbContext.LiveRoomPresence.SingleOrDefaultAsync(item => item.RoomId == roomId && item.UserId == userId, cancellationToken);
        if (presence is null)
        {
            presence = new LiveRoomPresence(roomId, userId, status, role);
            dbContext.LiveRoomPresence.Add(presence);
        }
        else
        {
            presence.UpdateStatus(status);
            presence.UpdateRole(role);
        }

        await dbContext.SaveChangesAsync(cancellationToken);
        return presence;
    }

    public async Task<IReadOnlyList<LiveRoomPresence>> GetPresenceAsync(Guid roomId, CancellationToken cancellationToken = default)
    {
        return await dbContext.LiveRoomPresence.AsNoTracking()
            .Where(item => item.RoomId == roomId)
            .OrderByDescending(item => item.LastSeen)
            .ToListAsync(cancellationToken);
    }

    public Task SaveChangesAsync(CancellationToken cancellationToken = default) => dbContext.SaveChangesAsync(cancellationToken);
}
