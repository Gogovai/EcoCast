using EcoCast.Domain.Entities;

namespace EcoCast.Domain.Interfaces;

public interface IPodcastLikeRepository
{
    Task<PodcastLike?> GetLikeAsync(Guid podcastId, Guid userId, CancellationToken cancellationToken = default);
    Task<IReadOnlyList<PodcastLike>> GetLikesAsync(Guid podcastId, CancellationToken cancellationToken = default);
    Task<int> GetLikeCountAsync(Guid podcastId, CancellationToken cancellationToken = default);
    Task<bool> HasLikedAsync(Guid podcastId, Guid userId, CancellationToken cancellationToken = default);
    Task AddLikeAsync(Guid podcastId, Guid userId, CancellationToken cancellationToken = default);
    Task RemoveLikeAsync(Guid podcastId, Guid userId, CancellationToken cancellationToken = default);
    Task SaveChangesAsync(CancellationToken cancellationToken = default);
}
