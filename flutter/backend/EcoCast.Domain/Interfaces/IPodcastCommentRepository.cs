using EcoCast.Domain.Entities;

namespace EcoCast.Domain.Interfaces;

public interface IPodcastCommentRepository
{
    Task<IReadOnlyList<PodcastComment>> GetCommentsAsync(Guid podcastId, CancellationToken cancellationToken = default);
    Task<int> GetCommentCountAsync(Guid podcastId, CancellationToken cancellationToken = default);
    Task AddCommentAsync(Guid podcastId, Guid userId, string text, CancellationToken cancellationToken = default);
    Task RemoveCommentAsync(Guid commentId, CancellationToken cancellationToken = default);
    Task SaveChangesAsync(CancellationToken cancellationToken = default);
}
