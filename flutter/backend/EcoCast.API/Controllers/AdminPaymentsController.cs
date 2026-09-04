using MediatR;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using EcoCast.Shared.Responses;

namespace EcoCast.API.Controllers;

[ApiController]
[Authorize(Roles = "Admin")]
[Route("api/v1/admin/payments")]
public sealed class AdminPaymentsController(IMediator mediator, EcoCast.Domain.Interfaces.ICreatorEconomyRepository repo) : ControllerBase
{
    private readonly IMediator _mediator = mediator;
    private readonly EcoCast.Domain.Interfaces.ICreatorEconomyRepository _repo = repo;

    [HttpGet("revenue-reports")]
    public async Task<ActionResult<ApiResponse<object>>> RevenueReports(CancellationToken cancellationToken)
    {
        var total = await _repo.GetPlatformRevenueAsync(cancellationToken);
        return Ok(ApiResponse<object>.Ok(new { totalPlatformRevenue = total }));
    }

    [HttpPost("withdrawals/{id:guid}/approve")]
    public async Task<ActionResult<ApiResponse<object>>> ApproveWithdrawal(Guid id, CancellationToken cancellationToken)
    {
        var withdrawal = await _repo.GetWithdrawalByIdAsync(id, cancellationToken);
        if (withdrawal is null)
            return NotFound(ApiResponse<object>.Fail("Withdrawal not found"));

        if (withdrawal.Status != "pending")
            return BadRequest(ApiResponse<object>.Fail("Withdrawal is not pending"));

        var wallet = await _repo.GetCreatorWalletAsync(withdrawal.CreatorId, cancellationToken);
        if (wallet is null)
            return BadRequest(ApiResponse<object>.Fail("Creator wallet not found"));

        // Approve and release funds
        withdrawal.Approve();
        wallet.ReleaseWithdrawal(withdrawal.Amount);
        var tx = new EcoCast.Domain.Entities.WalletTransaction(wallet.Id, withdrawal.CreatorId, "withdrawal", withdrawal.Amount, "Withdrawal approved", "completed");

        await _repo.UpdateWithdrawalAsync(withdrawal, cancellationToken);
        await _repo.AddWalletTransactionAsync(tx, cancellationToken);
        await _repo.AddOrUpdateCreatorWalletAsync(wallet, cancellationToken);
        await _repo.SaveChangesAsync(cancellationToken);

        return Ok(ApiResponse<object>.Ok(new { id = withdrawal.Id, status = "approved" }));
    }

    [HttpPost("gift-catalog")]
    public async Task<ActionResult<ApiResponse<object>>> UpsertGiftCatalog([FromBody] EcoCast.Domain.Entities.GiftCatalogItem item, CancellationToken cancellationToken)
    {
        var existing = await _repo.GetGiftByIdAsync(item.Id, cancellationToken);
        if (existing is null)
        {
            await _repo.AddOrUpdateGiftCatalogItemAsync(item, cancellationToken);
        }
        else
        {
            // merge basic fields
            existing = item;
            await _repo.AddOrUpdateGiftCatalogItemAsync(existing, cancellationToken);
        }

        await _repo.SaveChangesAsync(cancellationToken);
        return Ok(ApiResponse<object>.Ok(new { ok = true }));
    }

    [HttpPost("coin-packages")]
    public async Task<ActionResult<ApiResponse<object>>> UpsertCoinPackage([FromBody] EcoCast.Domain.Entities.CoinPackage package, CancellationToken cancellationToken)
    {
        var existing = await _repo.GetCoinPackageByIdAsync(package.Id, cancellationToken);
        if (existing is null)
        {
            await _repo.AddOrUpdateCoinPackageAsync(package, cancellationToken);
        }
        else
        {
            existing = package;
            await _repo.AddOrUpdateCoinPackageAsync(existing, cancellationToken);
        }

        await _repo.SaveChangesAsync(cancellationToken);
        return Ok(ApiResponse<object>.Ok(new { ok = true }));
    }
}
