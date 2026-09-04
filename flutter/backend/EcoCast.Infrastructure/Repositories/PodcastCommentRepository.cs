using Microsoft.EntityFrameworkCore;
using EcoCast.Domain.Entities;
using EcoCast.Domain.Interfaces;
using EcoCast.Infrastructure.Data;

namespace EcoCast.Infrastructure.Repositories;

public sealed class PodcastCommentRepository(EcoCastDbContext dbContext) : IPodcastCommentRepository
{
    public async Task<IReadOnlyList<PodcastComment>> GetCommentsAsync(Guid podcastId, CancellationToken cancellationToken = default) =>
        await dbContext.PodcastComments.Where(comment => comment.PodcastId == podcastId).OrderByDescending(comment => comment.CreatedAt).ToListAsync(cancellationToken);

    public async Task<int> GetCommentCountAsync(Guid podcastId, CancellationToken cancellationToken = default) =>
        await dbContext.PodcastComments.CountAsync(comment => comment.PodcastId == podcastId, cancellationToken);

    public async Task AddCommentAsync(Guid podcastId, Guid userId, string text, CancellationToken cancellationToken = default)
    {
        if (string.IsNullOrWhiteSpace(text)) return;
        dbContext.PodcastComments.Add(new PodcastComment(podcastId, userId, text));
        await SaveChangesAsync(cancellationToken);
    }

    public async Task RemoveCommentAsync(Guid commentId, CancellationToken cancellationToken = default)
    {
        var comment = await dbContext.PodcastComments.FindAsync([commentId], cancellationToken);
        if (comment is null) return;
        dbContext.PodcastComments.Remove(comment);
        await SaveChangesAsync(cancellationToken);
    }

    public Task SaveChangesAsync(CancellationToken cancellationToken = default) => dbContext.SaveChangesAsync(cancellationToken);
}
