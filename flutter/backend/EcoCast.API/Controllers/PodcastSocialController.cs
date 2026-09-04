using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using EcoCast.Application.Common.Interfaces;
using EcoCast.Shared.Responses;

namespace EcoCast.API.Controllers;

[ApiController]
[Authorize]
[Route("api/v1/podcasts/{podcastId:guid}/social")]
public sealed class PodcastSocialController(IPodcastSocialService socialService) : ControllerBase
{
    [HttpGet("likes")]
    public async Task<ActionResult<ApiResponse<PodcastSocialState>>> GetLikeState(Guid podcastId, CancellationToken cancellationToken)
    {
        var userId = GetUserId();
        var result = await socialService.GetLikeStateAsync(podcastId, userId, cancellationToken);
        return Ok(ApiResponse<PodcastSocialState>.Ok(result));
    }

    [HttpPost("likes/toggle")]
    public async Task<ActionResult<ApiResponse<PodcastSocialState>>> ToggleLike(Guid podcastId, CancellationToken cancellationToken)
    {
        var userId = GetUserId();
        var result = await socialService.ToggleLikeAsync(podcastId, userId, cancellationToken);
        return Ok(ApiResponse<PodcastSocialState>.Ok(result));
    }

    [HttpGet("follows")]
    public async Task<ActionResult<ApiResponse<PodcastSocialState>>> GetFollowState(Guid podcastId, CancellationToken cancellationToken)
    {
        var userId = GetUserId();
        var result = await socialService.GetFollowStateAsync(podcastId, userId, cancellationToken);
        return Ok(ApiResponse<PodcastSocialState>.Ok(result));
    }

    [HttpPost("follows/toggle")]
    public async Task<ActionResult<ApiResponse<PodcastSocialState>>> ToggleFollow(Guid podcastId, CancellationToken cancellationToken)
    {
        var userId = GetUserId();
        var result = await socialService.ToggleFollowAsync(podcastId, userId, cancellationToken);
        return Ok(ApiResponse<PodcastSocialState>.Ok(result));
    }

    [HttpGet("comments")]
    public async Task<ActionResult<ApiResponse<IReadOnlyList<PodcastCommentDto>>>> GetComments(Guid podcastId, CancellationToken cancellationToken)
    {
        var result = await socialService.GetCommentsAsync(podcastId, cancellationToken);
        return Ok(ApiResponse<IReadOnlyList<PodcastCommentDto>>.Ok(result));
    }

    [HttpPost("comments")]
    public async Task<ActionResult<ApiResponse<PodcastCommentDto>>> AddComment(Guid podcastId, [FromBody] CreateCommentRequest request, CancellationToken cancellationToken)
    {
        var userId = GetUserId();
        var result = await socialService.AddCommentAsync(podcastId, userId, request.Text, cancellationToken);
        return Ok(ApiResponse<PodcastCommentDto>.Ok(result));
    }

    private Guid GetUserId()
    {
        var subject = User.FindFirstValue(ClaimTypes.NameIdentifier) ?? User.FindFirstValue("sub");
        return Guid.Parse(subject ?? throw new UnauthorizedAccessException("The access token does not contain a valid user identifier."));
    }

    public sealed record CreateCommentRequest(string Text);
}
