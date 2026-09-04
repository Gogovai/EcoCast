using System.Security.Claims;
using MediatR;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using EcoCast.Application.Features.Payments.Commands;
using EcoCast.Shared.Responses;

namespace EcoCast.API.Controllers;

[ApiController]
[Authorize]
[Route("api/v1/payments")]
public sealed class PaymentsController(IMediator mediator, EcoCast.Domain.Interfaces.ICreatorEconomyRepository repo) : ControllerBase
{
    [HttpGet("coin-packages")]
    public async Task<ActionResult<ApiResponse<object>>> CoinPackages(CancellationToken cancellationToken)
    {
        var packages = await repo.GetCoinPackagesAsync(cancellationToken);
        return Ok(ApiResponse<object>.Ok(packages));
    }

    [HttpPost("coins/purchase")]
    public async Task<ActionResult<ApiResponse<PurchaseCoinsResult>>> PurchaseCoins([FromBody] PurchaseCoinsRequest request, CancellationToken cancellationToken)
    {
        var userId = GetUserId();
        var result = await mediator.Send(new PurchaseCoinsCommand(userId, request.PackageId), cancellationToken);
        return Ok(ApiResponse<PurchaseCoinsResult>.Ok(result));
    }

    [HttpGet("gifts")]
    public async Task<ActionResult<ApiResponse<IReadOnlyList<object>>>> GiftCatalog(CancellationToken cancellationToken)
    {
        var gifts = await repo.GetGiftCatalogAsync(cancellationToken);
        var result = gifts.Select(g => new { g.Id, g.Name, g.Description, g.Icon, g.Animation, g.CoinCost, g.Rarity, g.Category, g.Status }).ToList();
        return Ok(ApiResponse<IReadOnlyList<object>>.Ok(result));
    }

    [HttpPost("gifts/send")]
    public async Task<ActionResult<ApiResponse<SendGiftResult>>> SendGift([FromBody] SendGiftRequest request, CancellationToken cancellationToken)
    {
        var userId = GetUserId();
        var result = await mediator.Send(new SendGiftCommand(userId, request.CreatorId, request.RoomId, request.GiftId, request.CoinCost, request.PlatformCommissionRate), cancellationToken);
        return Ok(ApiResponse<SendGiftResult>.Ok(result));
    }

    private Guid GetUserId()
    {
        var subject = User.FindFirstValue(ClaimTypes.NameIdentifier) ?? User.FindFirstValue("sub");
        return Guid.TryParse(subject, out var userId) ? userId : Guid.Empty;
    }
}

public sealed record PurchaseCoinsRequest(Guid PackageId);
public sealed record SendGiftRequest(Guid CreatorId, Guid RoomId, Guid GiftId, int CoinCost, decimal PlatformCommissionRate);
