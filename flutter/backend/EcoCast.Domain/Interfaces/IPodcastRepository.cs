using EcoCast.Domain.Entities;

namespace EcoCast.Domain.Interfaces;

public interface IPodcastRepository
{
    Task<Podcast?> GetByIdAsync(Guid id, CancellationToken cancellationToken = default);
    Task<Podcast?> GetPublicByIdAsync(Guid id, CancellationToken cancellationToken = default);
    Task<IReadOnlyList<Podcast>> GetByCreatorIdAsync(Guid creatorId, CancellationToken cancellationToken = default);
    Task<IReadOnlyList<Podcast>> GetPublicAsync(CancellationToken cancellationToken = default);
    Task AddAsync(Podcast podcast, CancellationToken cancellationToken = default);
    void Update(Podcast podcast);
    void Remove(Podcast podcast);
    Task SaveChangesAsync(CancellationToken cancellationToken = default);
}
