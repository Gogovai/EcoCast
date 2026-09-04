using Microsoft.EntityFrameworkCore;
using EcoCast.Domain.Entities;
using EcoCast.Domain.Interfaces;
using EcoCast.Infrastructure.Data;

namespace EcoCast.Infrastructure.Repositories;

public sealed class PodcastRepository(EcoCastDbContext dbContext) : IPodcastRepository
{
    public Task<Podcast?> GetByIdAsync(Guid id, CancellationToken cancellationToken = default) =>
        dbContext.Podcasts.SingleOrDefaultAsync(podcast => podcast.Id == id, cancellationToken);

    public Task<Podcast?> GetPublicByIdAsync(Guid id, CancellationToken cancellationToken = default) =>
        dbContext.Podcasts
            .AsNoTracking()
            .SingleOrDefaultAsync(podcast => podcast.Id == id && podcast.IsPublic, cancellationToken);

    public async Task<IReadOnlyList<Podcast>> GetByCreatorIdAsync(
        Guid creatorId,
        CancellationToken cancellationToken = default) =>
        await dbContext.Podcasts
            .AsNoTracking()
            .Where(podcast => podcast.CreatorId == creatorId)
            .OrderByDescending(podcast => podcast.CreatedAt)
            .ToListAsync(cancellationToken);

    public async Task<IReadOnlyList<Podcast>> GetPublicAsync(CancellationToken cancellationToken = default) =>
        await dbContext.Podcasts
            .AsNoTracking()
            .Where(podcast => podcast.IsPublic)
            .OrderByDescending(podcast => podcast.CreatedAt)
            .ToListAsync(cancellationToken);

    public Task AddAsync(Podcast podcast, CancellationToken cancellationToken = default)
    {
        dbContext.Podcasts.Add(podcast);
        return Task.CompletedTask;
    }

    public void Update(Podcast podcast) => dbContext.Podcasts.Update(podcast);

    public void Remove(Podcast podcast) => dbContext.Podcasts.Remove(podcast);

    public Task SaveChangesAsync(CancellationToken cancellationToken = default) =>
        dbContext.SaveChangesAsync(cancellationToken);
}
