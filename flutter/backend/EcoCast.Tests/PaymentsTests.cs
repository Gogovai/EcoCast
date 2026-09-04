using System.Threading.Tasks;
using EcoCast.Application.Features.Payments.Commands;
using EcoCast.Application.Features.Payments.Handlers;
using EcoCast.Domain.Entities;
using EcoCast.Domain.Interfaces;
using Moq;
using Xunit;

namespace EcoCast.Tests;

public class PaymentsTests
{
    [Fact]
    public async Task PurchaseCoins_AddsBalance_WhenPackageExists()
    {
        var repo = new Mock<ICreatorEconomyRepository>();
        var userId = Guid.NewGuid();
        var pkg = new CoinPackage("Starter", 100, 1.99m);
        repo.Setup(r => r.GetCoinBalanceAsync(userId, default)).ReturnsAsync((CoinBalance?)null);
        repo.Setup(r => r.GetCoinPackagesAsync(default)).ReturnsAsync(new List<CoinPackage> { pkg });

        var handler = new PurchaseCoinsCommandHandler(repo.Object);
        var result = await handler.Handle(new PurchaseCoinsCommand(userId, pkg.Id), default);

        Assert.True(result.Success);
        Assert.Equal(100, result.CoinAmount);
    }

    [Fact]
    public async Task SendGift_DebitsSenderAndCreditsCreator()
    {
        var repo = new Mock<ICreatorEconomyRepository>();
        var senderId = Guid.NewGuid();
        var creatorId = Guid.NewGuid();
        var balance = new CoinBalance(senderId);
        balance.Credit(500);
        repo.Setup(r => r.GetCoinBalanceAsync(senderId, default)).ReturnsAsync(balance);
        repo.Setup(r => r.GetCreatorWalletAsync(creatorId, default)).ReturnsAsync((CreatorWallet?)null);

        var notifier = new Mock<EcoCast.Domain.Interfaces.ISupabaseNotifier>();
        notifier.Setup(n => n.NotifyGiftAsync(It.IsAny<EcoCast.Domain.Entities.GiftTransaction>(), default)).Returns(Task.CompletedTask);
        var handler = new SendGiftCommandHandler(repo.Object, notifier.Object);
        var giftId = Guid.NewGuid();
        var roomId = Guid.NewGuid();
        var result = await handler.Handle(new SendGiftCommand(senderId, creatorId, roomId, giftId, 100, 0.30m), default);

        Assert.True(result.Success);
        Assert.Equal(70m, result.CreatorShare);
    }

    [Fact]
    public async Task RequestWithdrawal_QueuesWithdrawal_WhenSufficientBalance()
    {
        var repo = new Mock<ICreatorEconomyRepository>();
        var creatorId = Guid.NewGuid();
        var wallet = new CreatorWallet(creatorId);
        wallet.Credit(100m, "gift");
        repo.Setup(r => r.GetCreatorWalletAsync(creatorId, default)).ReturnsAsync(wallet);

        var handler = new RequestWithdrawalCommandHandler(repo.Object);
        var result = await handler.Handle(new RequestWithdrawalCommand(creatorId, wallet.Id, 50m, null), default);

        Assert.True(result.Success);
    }
}
