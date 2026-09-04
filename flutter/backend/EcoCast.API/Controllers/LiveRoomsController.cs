using System.Security.Claims;
using Asp.Versioning;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using EcoCast.Domain.Entities;
using EcoCast.Domain.Interfaces;
using EcoCast.Shared.Responses;

namespace EcoCast.API.Controllers;

[ApiController]
[ApiVersion("1.0")]
[Route("api/v{version:apiVersion}/live-rooms")]
public sealed class LiveRoomsController(ILiveRoomRepository repository) : ControllerBase
{
    [HttpGet]
    [AllowAnonymous]
    public async Task<ActionResult<ApiResponse<IReadOnlyList<LiveRoom>>>> GetAll(CancellationToken cancellationToken)
    {
        var rooms = await repository.GetAllAsync(cancellationToken);
        return Ok(ApiResponse<IReadOnlyList<LiveRoom>>.Ok(rooms));
    }

    [HttpGet("{id:guid}")]
    [AllowAnonymous]
    public async Task<ActionResult<ApiResponse<LiveRoom>>> GetById(Guid id, CancellationToken cancellationToken)
    {
        var room = await repository.GetRoomAsync(id, cancellationToken);
        return room is null ? NotFound() : Ok(ApiResponse<LiveRoom>.Ok(room));
    }

    [HttpPost]
    [Authorize]
    public async Task<ActionResult<ApiResponse<LiveRoom>>> Create([FromBody] CreateLiveRoomRequest request, CancellationToken cancellationToken)
    {
        if (!TryGetUserId(out var userId)) return Unauthorized();
        var room = new LiveRoom(userId, request.Title, request.Description, request.Category, request.Language, request.CoverImageUrl, request.Status ?? "scheduled");
        var created = await repository.CreateRoomAsync(room, cancellationToken);
        return Ok(ApiResponse<LiveRoom>.Ok(created));
    }

    [HttpGet("{id:guid}/members")]
    [AllowAnonymous]
    public async Task<ActionResult<ApiResponse<IReadOnlyList<LiveRoomMember>>>> GetMembers(Guid id, CancellationToken cancellationToken)
    {
        var members = await repository.GetMembersAsync(id, cancellationToken);
        return Ok(ApiResponse<IReadOnlyList<LiveRoomMember>>.Ok(members));
    }

    [HttpGet("{id:guid}/messages")]
    [AllowAnonymous]
    public async Task<ActionResult<ApiResponse<IReadOnlyList<LiveRoomMessage>>>> GetMessages(Guid id, CancellationToken cancellationToken)
    {
        var messages = await repository.GetMessagesAsync(id, cancellationToken);
        return Ok(ApiResponse<IReadOnlyList<LiveRoomMessage>>.Ok(messages));
    }

    private bool TryGetUserId(out Guid userId)
    {
        var subject = User.FindFirstValue(ClaimTypes.NameIdentifier) ?? User.FindFirstValue("sub");
        return Guid.TryParse(subject, out userId);
    }
}

public sealed record CreateLiveRoomRequest(string Title, string? Description, string Category, string Language, string? CoverImageUrl, string? Status);
