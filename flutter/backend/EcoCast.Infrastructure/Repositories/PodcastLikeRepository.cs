using Microsoft.EntityFrameworkCore;
using EcoCast.Domain.Entities;
using EcoCast.Domain.Interfaces;
using EcoCast.Infrastructure.Data;

namespace EcoCast.Infrastructure.Repositories;

public sealed class PodcastLikeRepository(EcoCastDbContext dbContext) : IPodcastLikeRepository
{
    public async Task<PodcastLike?> GetLikeAsync(Guid podcastId, Guid userId, CancellationToken cancellationToken = default) =>
        await dbContext.PodcastLikes.SingleOrDefaultAsync(like => like.PodcastId == podcastId && like.UserId == userId, cancellationToken);

    public async Task<IReadOnlyList<PodcastLike>> GetLikesAsync(Guid podcastId, CancellationToken cancellationToken = default) =>
        await dbContext.PodcastLikes.Where(like => like.PodcastId == podcastId).ToListAsync(cancellationToken);

    public async Task<int> GetLikeCountAsync(Guid podcastId, CancellationToken cancellationToken = default) =>
        await dbContext.PodcastLikes.CountAsync(like => like.PodcastId == podcastId, cancellationToken);

    public async Task<bool> HasLikedAsync(Guid podcastId, Guid userId, CancellationToken cancellationToken = default) =>
        await dbContext.PodcastLikes.AnyAsync(like => like.PodcastId == podcastId && like.UserId == userId, cancellationToken);

    public async Task AddLikeAsync(Guid podcastId, Guid userId, CancellationToken cancellationToken = default)
    {
        if (await HasLikedAsync(podcastId, userId, cancellationToken)) return;
        dbContext.PodcastLikes.Add(new PodcastLike(podcastId, userId));
        await SaveChangesAsync(cancellationToken);
    }

    public async Task RemoveLikeAsync(Guid podcastId, Guid userId, CancellationToken cancellationToken = default)
    {
        var like = await GetLikeAsync(podcastId, userId, cancellationToken);
        if (like is null) return;
        dbContext.PodcastLikes.Remove(like);
        await SaveChangesAsync(cancellationToken);
    }

    public Task SaveChangesAsync(CancellationToken cancellationToken = default) => dbContext.SaveChangesAsync(cancellationToken);
}
