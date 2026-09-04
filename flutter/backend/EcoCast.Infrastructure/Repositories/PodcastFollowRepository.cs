using Microsoft.EntityFrameworkCore;
using EcoCast.Domain.Entities;
using EcoCast.Domain.Interfaces;
using EcoCast.Infrastructure.Data;

namespace EcoCast.Infrastructure.Repositories;

public sealed class PodcastFollowRepository(EcoCastDbContext dbContext) : IPodcastFollowRepository
{
    public async Task<PodcastFollow?> GetFollowAsync(Guid podcastId, Guid userId, CancellationToken cancellationToken = default) =>
        await dbContext.PodcastFollows.SingleOrDefaultAsync(follow => follow.PodcastId == podcastId && follow.UserId == userId, cancellationToken);

    public async Task<IReadOnlyList<PodcastFollow>> GetFollowsAsync(Guid podcastId, CancellationToken cancellationToken = default) =>
        await dbContext.PodcastFollows.Where(follow => follow.PodcastId == podcastId).ToListAsync(cancellationToken);

    public async Task<int> GetFollowerCountAsync(Guid podcastId, CancellationToken cancellationToken = default) =>
        await dbContext.PodcastFollows.CountAsync(follow => follow.PodcastId == podcastId, cancellationToken);

    public async Task<bool> IsFollowingAsync(Guid podcastId, Guid userId, CancellationToken cancellationToken = default) =>
        await dbContext.PodcastFollows.AnyAsync(follow => follow.PodcastId == podcastId && follow.UserId == userId, cancellationToken);

    public async Task AddFollowAsync(Guid podcastId, Guid userId, CancellationToken cancellationToken = default)
    {
        if (await IsFollowingAsync(podcastId, userId, cancellationToken)) return;
        dbContext.PodcastFollows.Add(new PodcastFollow(podcastId, userId));
        await SaveChangesAsync(cancellationToken);
    }

    public async Task RemoveFollowAsync(Guid podcastId, Guid userId, CancellationToken cancellationToken = default)
    {
        var follow = await GetFollowAsync(podcastId, userId, cancellationToken);
        if (follow is null) return;
        dbContext.PodcastFollows.Remove(follow);
        await SaveChangesAsync(cancellationToken);
    }

    public Task SaveChangesAsync(CancellationToken cancellationToken = default) => dbContext.SaveChangesAsync(cancellationToken);
}
