using EcoCast.Application.Common.Interfaces;
using EcoCast.Domain.Interfaces;

namespace EcoCast.Infrastructure.Services;

public sealed class PodcastSocialService(
    IPodcastLikeRepository likeRepository,
    IPodcastCommentRepository commentRepository,
    IPodcastFollowRepository followRepository) : IPodcastSocialService
{
    public async Task<PodcastSocialState> GetLikeStateAsync(Guid podcastId, Guid userId, CancellationToken cancellationToken = default)
    {
        var count = await likeRepository.GetLikeCountAsync(podcastId, cancellationToken);
        var isActive = await likeRepository.HasLikedAsync(podcastId, userId, cancellationToken);
        return new PodcastSocialState(podcastId, userId, count, isActive);
    }

    public async Task<PodcastSocialState> ToggleLikeAsync(Guid podcastId, Guid userId, CancellationToken cancellationToken = default)
    {
        var hasLiked = await likeRepository.HasLikedAsync(podcastId, userId, cancellationToken);
        if (hasLiked)
        {
            await likeRepository.RemoveLikeAsync(podcastId, userId, cancellationToken);
            return new PodcastSocialState(podcastId, userId, await likeRepository.GetLikeCountAsync(podcastId, cancellationToken), false);
        }

        await likeRepository.AddLikeAsync(podcastId, userId, cancellationToken);
        return new PodcastSocialState(podcastId, userId, await likeRepository.GetLikeCountAsync(podcastId, cancellationToken), true);
    }

    public async Task<PodcastSocialState> GetFollowStateAsync(Guid podcastId, Guid userId, CancellationToken cancellationToken = default)
    {
        var count = await followRepository.GetFollowerCountAsync(podcastId, cancellationToken);
        var isActive = await followRepository.IsFollowingAsync(podcastId, userId, cancellationToken);
        return new PodcastSocialState(podcastId, userId, count, isActive);
    }

    public async Task<PodcastSocialState> ToggleFollowAsync(Guid podcastId, Guid userId, CancellationToken cancellationToken = default)
    {
        var isFollowing = await followRepository.IsFollowingAsync(podcastId, userId, cancellationToken);
        if (isFollowing)
        {
            await followRepository.RemoveFollowAsync(podcastId, userId, cancellationToken);
            return new PodcastSocialState(podcastId, userId, await followRepository.GetFollowerCountAsync(podcastId, cancellationToken), false);
        }

        await followRepository.AddFollowAsync(podcastId, userId, cancellationToken);
        return new PodcastSocialState(podcastId, userId, await followRepository.GetFollowerCountAsync(podcastId, cancellationToken), true);
    }

    public async Task<IReadOnlyList<PodcastCommentDto>> GetCommentsAsync(Guid podcastId, CancellationToken cancellationToken = default)
    {
        var comments = await commentRepository.GetCommentsAsync(podcastId, cancellationToken);
        return comments.Select(comment => new PodcastCommentDto(comment.Id, comment.PodcastId, comment.UserId, comment.Text, comment.CreatedAt)).ToList();
    }

    public async Task<PodcastCommentDto> AddCommentAsync(Guid podcastId, Guid userId, string text, CancellationToken cancellationToken = default)
    {
        await commentRepository.AddCommentAsync(podcastId, userId, text, cancellationToken);
        var comment = (await commentRepository.GetCommentsAsync(podcastId, cancellationToken)).FirstOrDefault(comment => comment.UserId == userId && comment.Text == text.Trim());
        return comment is null
            ? throw new InvalidOperationException("The comment could not be saved.")
            : new PodcastCommentDto(comment.Id, comment.PodcastId, comment.UserId, comment.Text, comment.CreatedAt);
    }
}
