using MediatR;
using EcoCast.Application.Features.Payments.Commands;
using EcoCast.Domain.Entities;
using EcoCast.Domain.Interfaces;
using Serilog;

namespace EcoCast.Application.Features.Payments.Handlers;

public sealed class SendGiftCommandHandler(ICreatorEconomyRepository repository, EcoCast.Domain.Interfaces.ISupabaseNotifier notifier) : IRequestHandler<SendGiftCommand, SendGiftResult>
{
    public async Task<SendGiftResult> Handle(SendGiftCommand request, CancellationToken cancellationToken)
    {
        var balance = await repository.GetCoinBalanceAsync(request.FromUserId, cancellationToken);
        if (balance is null)
        {
            return new SendGiftResult(false, "No coin balance found.", 0, 0);
        }

        if (!balance.TryDebit(request.CoinCost))
        {
            return new SendGiftResult(false, "Insufficient coin balance.", 0, 0);
        }

        var wallet = await repository.GetCreatorWalletAsync(request.CreatorId, cancellationToken) ?? new CreatorWallet(request.CreatorId);
        var creatorShare = request.CoinCost * (decimal)0.70;
        var platformShare = request.CoinCost * (decimal)0.30;
        wallet.Credit(creatorShare, "gift");

        var giftTransaction = new GiftTransaction(request.FromUserId, request.CreatorId, request.GiftId, request.RoomId, request.CoinCost, creatorShare, platformShare);
        var walletTransaction = new WalletTransaction(wallet.Id, request.FromUserId, "gift_received", creatorShare, "Gift income credited");
        var platformRevenue = new PlatformRevenue(giftTransaction.Id, platformShare, "gift");

        await repository.AddGiftTransactionAsync(giftTransaction, cancellationToken);
        await repository.AddPlatformRevenueAsync(platformRevenue, cancellationToken);
        Log.Information("Gift sent {GiftId} from {FromUser} to {Creator} cost={Cost}", giftTransaction.GiftId, giftTransaction.FromUserId, giftTransaction.CreatorId, giftTransaction.CoinCost);
        await repository.AddOrUpdateCreatorWalletAsync(wallet, cancellationToken);
        await repository.AddWalletTransactionAsync(walletTransaction, cancellationToken);
        await repository.AddCoinBalanceAsync(balance, cancellationToken);
        await repository.SaveChangesAsync(cancellationToken);

        try
        {
            // best-effort: notify Supabase to broadcast this gift to realtime subscribers
            await notifier.NotifyGiftAsync(giftTransaction, cancellationToken);
        }
        catch (Exception ex)
        {
            Log.Warning(ex, "Failed to notify Supabase about gift {GiftId}", giftTransaction.Id);
        }

        return new SendGiftResult(true, "Gift sent.", creatorShare, platformShare);
    }
}
