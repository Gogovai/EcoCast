using Microsoft.EntityFrameworkCore;
using EcoCast.Domain.Entities;
using EcoCast.Domain.Interfaces;
using EcoCast.Infrastructure.Data;

namespace EcoCast.Infrastructure.Repositories;

public sealed class EpisodeRepository(EcoCastDbContext dbContext) : IEpisodeRepository
{
    public Task<Episode?> GetByIdAsync(Guid id, CancellationToken cancellationToken = default) =>
        dbContext.Episodes
            .Include(episode => episode.Podcast)
            .SingleOrDefaultAsync(episode => episode.Id == id, cancellationToken);

    public Task<Episode?> GetPublicByIdAsync(Guid id, CancellationToken cancellationToken = default) =>
        dbContext.Episodes
            .AsNoTracking()
            .Include(episode => episode.Podcast)
            .SingleOrDefaultAsync(episode => episode.Id == id && episode.IsPublished && episode.Podcast.IsPublic, cancellationToken);

    public async Task<IReadOnlyList<Episode>> GetByPodcastIdAsync(Guid podcastId, CancellationToken cancellationToken = default) =>
        await dbContext.Episodes
            .AsNoTracking()
            .Include(episode => episode.Podcast)
            .Where(episode => episode.PodcastId == podcastId && episode.IsPublished && episode.Podcast.IsPublic)
            .OrderBy(episode => episode.SeasonNumber)
            .ThenBy(episode => episode.EpisodeNumber)
            .ToListAsync(cancellationToken);

    public async Task<IReadOnlyList<Episode>> GetByCreatorIdAsync(Guid creatorId, CancellationToken cancellationToken = default) =>
        await dbContext.Episodes
            .AsNoTracking()
            .Include(episode => episode.Podcast)
            .Where(episode => episode.Podcast.CreatorId == creatorId)
            .OrderByDescending(episode => episode.CreatedAt)
            .ToListAsync(cancellationToken);

    public Task AddAsync(Episode episode, CancellationToken cancellationToken = default)
    {
        dbContext.Episodes.Add(episode);
        return Task.CompletedTask;
    }

    public void Update(Episode episode) => dbContext.Episodes.Update(episode);

    public void Remove(Episode episode) => dbContext.Episodes.Remove(episode);

    public Task SaveChangesAsync(CancellationToken cancellationToken = default) =>
        dbContext.SaveChangesAsync(cancellationToken);
}
