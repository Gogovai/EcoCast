namespace EcoCast.Application.Common.Interfaces;

public interface IPodcastSocialService
{
    Task<PodcastSocialState> GetLikeStateAsync(Guid podcastId, Guid userId, CancellationToken cancellationToken = default);
    Task<PodcastSocialState> ToggleLikeAsync(Guid podcastId, Guid userId, CancellationToken cancellationToken = default);
    Task<PodcastSocialState> GetFollowStateAsync(Guid podcastId, Guid userId, CancellationToken cancellationToken = default);
    Task<PodcastSocialState> ToggleFollowAsync(Guid podcastId, Guid userId, CancellationToken cancellationToken = default);
    Task<IReadOnlyList<PodcastCommentDto>> GetCommentsAsync(Guid podcastId, CancellationToken cancellationToken = default);
    Task<PodcastCommentDto> AddCommentAsync(Guid podcastId, Guid userId, string text, CancellationToken cancellationToken = default);
}

public sealed record PodcastSocialState(Guid PodcastId, Guid UserId, int Count, bool IsActive);

public sealed record PodcastCommentDto(Guid Id, Guid PodcastId, Guid UserId, string Text, DateTimeOffset CreatedAt);
