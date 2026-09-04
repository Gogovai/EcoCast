using System.Security.Claims;
using Asp.Versioning;
using MediatR;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using EcoCast.Application.Features.Podcasts.Commands;
using EcoCast.Application.Features.Podcasts.DTOs;
using EcoCast.Application.Features.Podcasts.Queries;
using EcoCast.Shared.Responses;

namespace EcoCast.API.Controllers;

[ApiController]
[ApiVersion("1.0")]
[Route("api/v{version:apiVersion}/podcasts")]
public sealed class PodcastsController(IMediator mediator) : ControllerBase
{
    [HttpGet]
    [AllowAnonymous]
    [ProducesResponseType(typeof(ApiResponse<IReadOnlyList<PodcastResponse>>), StatusCodes.Status200OK)]
    public async Task<ActionResult<ApiResponse<IReadOnlyList<PodcastResponse>>>> GetPublic(
        CancellationToken cancellationToken)
    {
        var result = await mediator.Send(new GetPublicPodcastsQuery(), cancellationToken);
        return Ok(ApiResponse<IReadOnlyList<PodcastResponse>>.Ok(result));
    }

    [HttpGet("{id:guid}")]
    [AllowAnonymous]
    [ProducesResponseType(typeof(ApiResponse<PodcastResponse>), StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    public async Task<ActionResult<ApiResponse<PodcastResponse>>> GetById(
        Guid id,
        CancellationToken cancellationToken)
    {
        var result = await mediator.Send(new GetPodcastByIdQuery(id), cancellationToken);
        return result is null ? NotFound() : Ok(ApiResponse<PodcastResponse>.Ok(result));
    }

    [HttpPost]
    [Authorize]
    [ProducesResponseType(typeof(ApiResponse<PodcastResponse>), StatusCodes.Status200OK)]
    [ProducesResponseType(typeof(ApiErrorResponse), StatusCodes.Status401Unauthorized)]
    public async Task<ActionResult<ApiResponse<PodcastResponse>>> Create(
        [FromBody] CreatePodcastRequest request,
        CancellationToken cancellationToken)
    {
        if (!TryGetUserId(out var userId))
        {
            return Unauthorized(ApiErrorResponse.Create("The access token does not contain a valid user identifier.", []));
        }

        var result = await mediator.Send(new CreatePodcastCommand(userId, request), cancellationToken);
        return Ok(ApiResponse<PodcastResponse>.Ok(result, "Podcast created successfully."));
    }

    [HttpGet("me")]
    [Authorize]
    [ProducesResponseType(typeof(ApiResponse<IReadOnlyList<PodcastResponse>>), StatusCodes.Status200OK)]
    [ProducesResponseType(typeof(ApiErrorResponse), StatusCodes.Status401Unauthorized)]
    public async Task<ActionResult<ApiResponse<IReadOnlyList<PodcastResponse>>>> GetMine(
        CancellationToken cancellationToken)
    {
        if (!TryGetUserId(out var userId))
        {
            return Unauthorized(ApiErrorResponse.Create("The access token does not contain a valid user identifier.", []));
        }

        var result = await mediator.Send(new GetMyPodcastsQuery(userId), cancellationToken);
        return Ok(ApiResponse<IReadOnlyList<PodcastResponse>>.Ok(result));
    }

    [HttpPut("{id:guid}")]
    [Authorize]
    [ProducesResponseType(typeof(ApiResponse<PodcastResponse>), StatusCodes.Status200OK)]
    [ProducesResponseType(typeof(ApiErrorResponse), StatusCodes.Status401Unauthorized)]
    public async Task<ActionResult<ApiResponse<PodcastResponse>>> Update(
        Guid id,
        [FromBody] UpdatePodcastRequest request,
        CancellationToken cancellationToken)
    {
        if (!TryGetUserId(out var userId))
        {
            return Unauthorized(ApiErrorResponse.Create("The access token does not contain a valid user identifier.", []));
        }

        var result = await mediator.Send(new UpdatePodcastCommand(userId, id, request), cancellationToken);
        return Ok(ApiResponse<PodcastResponse>.Ok(result, "Podcast updated successfully."));
    }

    [HttpDelete("{id:guid}")]
    [Authorize]
    [ProducesResponseType(typeof(ApiResponse<string>), StatusCodes.Status200OK)]
    [ProducesResponseType(typeof(ApiErrorResponse), StatusCodes.Status401Unauthorized)]
    public async Task<ActionResult<ApiResponse<string>>> Delete(
        Guid id,
        CancellationToken cancellationToken)
    {
        if (!TryGetUserId(out var userId))
        {
            return Unauthorized(ApiErrorResponse.Create("The access token does not contain a valid user identifier.", []));
        }

        await mediator.Send(new DeletePodcastCommand(userId, id), cancellationToken);
        return Ok(ApiResponse<string>.Ok("Podcast deleted successfully.", "Podcast deleted successfully."));
    }

    private bool TryGetUserId(out Guid userId)
    {
        var subject = User.FindFirstValue(ClaimTypes.NameIdentifier) ?? User.FindFirstValue("sub");
        return Guid.TryParse(subject, out userId);
    }
}
