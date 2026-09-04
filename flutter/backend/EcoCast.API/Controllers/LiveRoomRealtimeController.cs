using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using EcoCast.Domain.Interfaces;
using EcoCast.Shared.Responses;

namespace EcoCast.API.Controllers;

[ApiController]
[Route("api/v1/live-rooms")]
public sealed class LiveRoomRealtimeController(ILiveRoomRealtimeRepository repository) : ControllerBase
{
    [HttpPost("{roomId:guid}/reactions")]
    [Authorize]
    public async Task<ActionResult<ApiResponse<object>>> AddReaction(Guid roomId, [FromBody] AddReactionRequest request, CancellationToken cancellationToken)
    {
        var reaction = await repository.AddReactionAsync(roomId, request.UserId, request.ReactionType, cancellationToken);
        return Ok(ApiResponse<object>.Ok(new { reaction.Id, reaction.RoomId, reaction.UserId, reaction.ReactionType, reaction.CreatedAt }));
    }

    [HttpGet("{roomId:guid}/reactions")]
    [AllowAnonymous]
    public async Task<ActionResult<ApiResponse<IReadOnlyList<object>>>> GetReactions(Guid roomId, CancellationToken cancellationToken)
    {
        var reactions = await repository.GetReactionsAsync(roomId, cancellationToken);
        return Ok(ApiResponse<IReadOnlyList<object>>.Ok(reactions.Select(item => new { item.Id, item.RoomId, item.UserId, item.ReactionType, item.CreatedAt }).ToList()));
    }

    [HttpPost("{roomId:guid}/analytics")]
    [Authorize]
    public async Task<ActionResult<ApiResponse<object>>> UpsertAnalytics(Guid roomId, [FromBody] UpsertAnalyticsRequest request, CancellationToken cancellationToken)
    {
        var analytics = await repository.UpsertAnalyticsAsync(roomId, request.PeakListeners, request.CurrentListeners, request.TotalReactions, request.TotalMessages, request.TotalShares, request.NewFollowers, request.AverageWatchTime, request.RoomDuration, request.EngagementScore, cancellationToken);
        return Ok(ApiResponse<object>.Ok(new { analytics.RoomId, analytics.PeakListeners, analytics.CurrentListeners, analytics.TotalReactions, analytics.TotalMessages, analytics.TotalShares, analytics.NewFollowers, analytics.AverageWatchTime, analytics.RoomDuration, analytics.EngagementScore, analytics.UpdatedAt }));
    }

    [HttpGet("{roomId:guid}/analytics")]
    [AllowAnonymous]
    public async Task<ActionResult<ApiResponse<object>>> GetAnalytics(Guid roomId, CancellationToken cancellationToken)
    {
        var analytics = await repository.GetAnalyticsAsync(roomId, cancellationToken);
        return analytics is null ? NotFound() : Ok(ApiResponse<object>.Ok(new { analytics.RoomId, analytics.PeakListeners, analytics.CurrentListeners, analytics.TotalReactions, analytics.TotalMessages, analytics.TotalShares, analytics.NewFollowers, analytics.AverageWatchTime, analytics.RoomDuration, analytics.EngagementScore, analytics.UpdatedAt }));
    }

    [HttpPost("{roomId:guid}/presence")]
    [Authorize]
    public async Task<ActionResult<ApiResponse<object>>> UpsertPresence(Guid roomId, [FromBody] UpsertPresenceRequest request, CancellationToken cancellationToken)
    {
        var presence = await repository.UpsertPresenceAsync(roomId, request.UserId, request.Status, request.Role, cancellationToken);
        return Ok(ApiResponse<object>.Ok(new { presence.RoomId, presence.UserId, presence.Status, presence.Role, presence.JoinedAt, presence.LastSeen }));
    }

    [HttpGet("{roomId:guid}/presence")]
    [AllowAnonymous]
    public async Task<ActionResult<ApiResponse<IReadOnlyList<object>>>> GetPresence(Guid roomId, CancellationToken cancellationToken)
    {
        var presence = await repository.GetPresenceAsync(roomId, cancellationToken);
        return Ok(ApiResponse<IReadOnlyList<object>>.Ok(presence.Select(item => new { item.RoomId, item.UserId, item.Status, item.Role, item.JoinedAt, item.LastSeen }).ToList()));
    }
}

public sealed record AddReactionRequest(Guid UserId, string ReactionType);
public sealed record UpsertAnalyticsRequest(int PeakListeners, int CurrentListeners, int TotalReactions, int TotalMessages, int TotalShares, int NewFollowers, double AverageWatchTime, double RoomDuration, double EngagementScore);
public sealed record UpsertPresenceRequest(Guid UserId, string Status, string Role);
