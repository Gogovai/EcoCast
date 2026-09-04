using EcoCast.Domain.Entities;

namespace EcoCast.Domain.Interfaces;

public interface IEpisodeRepository
{
    Task<Episode?> GetByIdAsync(Guid id, CancellationToken cancellationToken = default);
    Task<Episode?> GetPublicByIdAsync(Guid id, CancellationToken cancellationToken = default);
    Task<IReadOnlyList<Episode>> GetByPodcastIdAsync(Guid podcastId, CancellationToken cancellationToken = default);
    Task<IReadOnlyList<Episode>> GetByCreatorIdAsync(Guid creatorId, CancellationToken cancellationToken = default);
    Task AddAsync(Episode episode, CancellationToken cancellationToken = default);
    void Update(Episode episode);
    void Remove(Episode episode);
    Task SaveChangesAsync(CancellationToken cancellationToken = default);
}
