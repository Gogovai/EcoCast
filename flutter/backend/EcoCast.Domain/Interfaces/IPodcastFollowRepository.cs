using EcoCast.Domain.Entities;

namespace EcoCast.Domain.Interfaces;

public interface IPodcastFollowRepository
{
    Task<PodcastFollow?> GetFollowAsync(Guid podcastId, Guid userId, CancellationToken cancellationToken = default);
    Task<IReadOnlyList<PodcastFollow>> GetFollowsAsync(Guid podcastId, CancellationToken cancellationToken = default);
    Task<int> GetFollowerCountAsync(Guid podcastId, CancellationToken cancellationToken = default);
    Task<bool> IsFollowingAsync(Guid podcastId, Guid userId, CancellationToken cancellationToken = default);
    Task AddFollowAsync(Guid podcastId, Guid userId, CancellationToken cancellationToken = default);
    Task RemoveFollowAsync(Guid podcastId, Guid userId, CancellationToken cancellationToken = default);
    Task SaveChangesAsync(CancellationToken cancellationToken = default);
}
