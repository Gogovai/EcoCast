using Microsoft.EntityFrameworkCore;
using EcoCast.Domain.Entities;
using EcoCast.Domain.Interfaces;
using EcoCast.Infrastructure.Data;

namespace EcoCast.Infrastructure.Repositories;

public sealed class CreatorEconomyRepository(EcoCastDbContext dbContext) : ICreatorEconomyRepository
{
    public async Task<CoinBalance?> GetCoinBalanceAsync(Guid userId, CancellationToken cancellationToken = default)
        => await dbContext.CoinBalances.AsNoTracking().SingleOrDefaultAsync(item => item.UserId == userId, cancellationToken);

    public Task AddCoinBalanceAsync(CoinBalance balance, CancellationToken cancellationToken = default)
    {
        dbContext.CoinBalances.Add(balance);
        return Task.CompletedTask;
    }

    public async Task<IReadOnlyList<CoinPackage>> GetCoinPackagesAsync(CancellationToken cancellationToken = default)
        => await dbContext.CoinPackages.AsNoTracking().OrderBy(item => item.SortOrder).ToListAsync(cancellationToken);

    public async Task<IReadOnlyList<GiftCatalogItem>> GetGiftCatalogAsync(CancellationToken cancellationToken = default)
        => await dbContext.GiftCatalogItems.AsNoTracking().Where(item => item.Status == "active").ToListAsync(cancellationToken);

    public async Task<CreatorWallet?> GetCreatorWalletAsync(Guid creatorId, CancellationToken cancellationToken = default)
        => await dbContext.CreatorWallets.AsNoTracking().SingleOrDefaultAsync(item => item.CreatorId == creatorId, cancellationToken);

    public Task AddOrUpdateCreatorWalletAsync(CreatorWallet wallet, CancellationToken cancellationToken = default)
    {
        dbContext.CreatorWallets.Update(wallet);
        return Task.CompletedTask;
    }

    public Task AddGiftTransactionAsync(GiftTransaction transaction, CancellationToken cancellationToken = default)
    {
        dbContext.GiftTransactions.Add(transaction);
        return Task.CompletedTask;
    }

    public Task AddWalletTransactionAsync(WalletTransaction transaction, CancellationToken cancellationToken = default)
    {
        dbContext.WalletTransactions.Add(transaction);
        return Task.CompletedTask;
    }

    public Task AddWithdrawalAsync(WithdrawalRequest withdrawal, CancellationToken cancellationToken = default)
    {
        dbContext.Withdrawals.Add(withdrawal);
        return Task.CompletedTask;
    }

    public async Task<IReadOnlyList<WithdrawalRequest>> GetWithdrawalsAsync(Guid creatorId, CancellationToken cancellationToken = default)
        => await dbContext.Withdrawals.AsNoTracking().Where(item => item.CreatorId == creatorId).OrderByDescending(item => item.CreatedAt).ToListAsync(cancellationToken);

    public async Task<IReadOnlyList<WalletTransaction>> GetWalletTransactionsAsync(Guid walletId, CancellationToken cancellationToken = default)
        => await dbContext.WalletTransactions.AsNoTracking().Where(item => item.WalletId == walletId).OrderByDescending(item => item.CreatedAt).ToListAsync(cancellationToken);

    public async Task<IReadOnlyList<GiftTransaction>> GetGiftTransactionsAsync(Guid creatorId, CancellationToken cancellationToken = default)
        => await dbContext.GiftTransactions.AsNoTracking().Where(item => item.CreatorId == creatorId).OrderByDescending(item => item.CreatedAt).ToListAsync(cancellationToken);

    public async Task<CoinPackage?> GetCoinPackageByIdAsync(Guid id, CancellationToken cancellationToken = default)
        => await dbContext.CoinPackages.AsNoTracking().SingleOrDefaultAsync(item => item.Id == id, cancellationToken);

    public Task AddOrUpdateCoinPackageAsync(CoinPackage package, CancellationToken cancellationToken = default)
    {
        dbContext.CoinPackages.Update(package);
        return Task.CompletedTask;
    }

    public async Task<GiftCatalogItem?> GetGiftByIdAsync(Guid id, CancellationToken cancellationToken = default)
        => await dbContext.GiftCatalogItems.AsNoTracking().SingleOrDefaultAsync(item => item.Id == id, cancellationToken);

    public Task AddOrUpdateGiftCatalogItemAsync(GiftCatalogItem item, CancellationToken cancellationToken = default)
    {
        dbContext.GiftCatalogItems.Update(item);
        return Task.CompletedTask;
    }

    public async Task<WithdrawalRequest?> GetWithdrawalByIdAsync(Guid id, CancellationToken cancellationToken = default)
        => await dbContext.Withdrawals.SingleOrDefaultAsync(item => item.Id == id, cancellationToken);

    public Task UpdateWithdrawalAsync(WithdrawalRequest withdrawal, CancellationToken cancellationToken = default)
    {
        dbContext.Withdrawals.Update(withdrawal);
        return Task.CompletedTask;
    }

    public async Task<decimal> GetPlatformRevenueAsync(CancellationToken cancellationToken = default)
        => await dbContext.PlatformRevenue.SumAsync(p => (decimal?)p.Amount, cancellationToken) ?? 0m;

    public Task AddPlatformRevenueAsync(PlatformRevenue revenue, CancellationToken cancellationToken = default)
    {
        dbContext.PlatformRevenue.Add(revenue);
        return Task.CompletedTask;
    }

    public Task SaveChangesAsync(CancellationToken cancellationToken = default) => dbContext.SaveChangesAsync(cancellationToken);
}
