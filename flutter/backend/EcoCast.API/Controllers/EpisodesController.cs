using System.Security.Claims;
using Asp.Versioning;
using MediatR;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using EcoCast.Application.Features.Episodes.Commands;
using EcoCast.Application.Features.Episodes.DTOs;
using EcoCast.Application.Features.Episodes.Queries;
using EcoCast.Shared.Responses;

namespace EcoCast.API.Controllers;

[ApiController]
[ApiVersion("1.0")]
[Route("api/v{version:apiVersion}/episodes")]
public sealed class EpisodesController(IMediator mediator) : ControllerBase
{
    [HttpPost]
    [Authorize]
    public async Task<ActionResult<ApiResponse<EpisodeResponse>>> Create(
        [FromBody] CreateEpisodeRequest request, CancellationToken cancellationToken)
    {
        if (!TryGetUserId(out var userId)) return UnauthorizedResponse();
        var result = await mediator.Send(new CreateEpisodeCommand(userId, request), cancellationToken);
        return Ok(ApiResponse<EpisodeResponse>.Ok(result, "Episode created successfully."));
    }

    [HttpGet("{id:guid}")]
    [AllowAnonymous]
    public async Task<ActionResult<ApiResponse<EpisodeResponse>>> GetById(Guid id, CancellationToken cancellationToken)
    {
        var result = await mediator.Send(new GetEpisodeByIdQuery(id), cancellationToken);
        return result is null ? NotFound() : Ok(ApiResponse<EpisodeResponse>.Ok(result));
    }

    [HttpGet("podcast/{podcastId:guid}")]
    [AllowAnonymous]
    public async Task<ActionResult<ApiResponse<IReadOnlyList<EpisodeResponse>>>> GetByPodcast(
        Guid podcastId, CancellationToken cancellationToken)
    {
        var result = await mediator.Send(new GetPodcastEpisodesQuery(podcastId), cancellationToken);
        return Ok(ApiResponse<IReadOnlyList<EpisodeResponse>>.Ok(result));
    }

    [HttpGet("me")]
    [Authorize]
    public async Task<ActionResult<ApiResponse<IReadOnlyList<EpisodeResponse>>>> GetMine(CancellationToken cancellationToken)
    {
        if (!TryGetUserId(out var userId)) return UnauthorizedResponse();
        var result = await mediator.Send(new GetMyEpisodesQuery(userId), cancellationToken);
        return Ok(ApiResponse<IReadOnlyList<EpisodeResponse>>.Ok(result));
    }

    [HttpPut("{id:guid}")]
    [Authorize]
    public async Task<ActionResult<ApiResponse<EpisodeResponse>>> Update(
        Guid id, [FromBody] UpdateEpisodeRequest request, CancellationToken cancellationToken)
    {
        if (!TryGetUserId(out var userId)) return UnauthorizedResponse();
        var result = await mediator.Send(new UpdateEpisodeCommand(userId, id, request), cancellationToken);
        return Ok(ApiResponse<EpisodeResponse>.Ok(result, "Episode updated successfully."));
    }

    [HttpDelete("{id:guid}")]
    [Authorize]
    public async Task<ActionResult<ApiResponse<string>>> Delete(Guid id, CancellationToken cancellationToken)
    {
        if (!TryGetUserId(out var userId)) return UnauthorizedResponse();
        await mediator.Send(new DeleteEpisodeCommand(userId, id), cancellationToken);
        return Ok(ApiResponse<string>.Ok("Episode deleted successfully.", "Episode deleted successfully."));
    }

    [HttpPost("{id:guid}/publish")]
    [Authorize]
    public async Task<ActionResult<ApiResponse<EpisodeResponse>>> Publish(Guid id, CancellationToken cancellationToken)
    {
        if (!TryGetUserId(out var userId)) return UnauthorizedResponse();
        var result = await mediator.Send(new PublishEpisodeCommand(userId, id), cancellationToken);
        return Ok(ApiResponse<EpisodeResponse>.Ok(result, "Episode published successfully."));
    }

    private bool TryGetUserId(out Guid userId)
    {
        var subject = User.FindFirstValue(ClaimTypes.NameIdentifier) ?? User.FindFirstValue("sub");
        return Guid.TryParse(subject, out userId);
    }

    private UnauthorizedObjectResult UnauthorizedResponse() =>
        Unauthorized(ApiErrorResponse.Create("The access token does not contain a valid user identifier.", []));
}
