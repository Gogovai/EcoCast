using EcoCast.Domain.Entities;

namespace EcoCast.Domain.Interfaces;

public interface ICreatorEconomyRepository
{
    Task<CoinBalance?> GetCoinBalanceAsync(Guid userId, CancellationToken cancellationToken = default);
    Task AddCoinBalanceAsync(CoinBalance balance, CancellationToken cancellationToken = default);
    Task<IReadOnlyList<CoinPackage>> GetCoinPackagesAsync(CancellationToken cancellationToken = default);
    Task<IReadOnlyList<GiftCatalogItem>> GetGiftCatalogAsync(CancellationToken cancellationToken = default);
    Task<CreatorWallet?> GetCreatorWalletAsync(Guid creatorId, CancellationToken cancellationToken = default);
    Task AddOrUpdateCreatorWalletAsync(CreatorWallet wallet, CancellationToken cancellationToken = default);
    Task AddGiftTransactionAsync(GiftTransaction transaction, CancellationToken cancellationToken = default);
    Task AddWalletTransactionAsync(WalletTransaction transaction, CancellationToken cancellationToken = default);
    Task AddWithdrawalAsync(WithdrawalRequest withdrawal, CancellationToken cancellationToken = default);
    Task<IReadOnlyList<WithdrawalRequest>> GetWithdrawalsAsync(Guid creatorId, CancellationToken cancellationToken = default);
    Task<IReadOnlyList<WalletTransaction>> GetWalletTransactionsAsync(Guid walletId, CancellationToken cancellationToken = default);
    Task<IReadOnlyList<GiftTransaction>> GetGiftTransactionsAsync(Guid creatorId, CancellationToken cancellationToken = default);
    Task<CoinPackage?> GetCoinPackageByIdAsync(Guid id, CancellationToken cancellationToken = default);
    Task AddOrUpdateCoinPackageAsync(CoinPackage package, CancellationToken cancellationToken = default);
    Task<GiftCatalogItem?> GetGiftByIdAsync(Guid id, CancellationToken cancellationToken = default);
    Task AddOrUpdateGiftCatalogItemAsync(GiftCatalogItem item, CancellationToken cancellationToken = default);
    Task<WithdrawalRequest?> GetWithdrawalByIdAsync(Guid id, CancellationToken cancellationToken = default);
    Task UpdateWithdrawalAsync(WithdrawalRequest withdrawal, CancellationToken cancellationToken = default);
    Task<decimal> GetPlatformRevenueAsync(CancellationToken cancellationToken = default);
    Task AddPlatformRevenueAsync(PlatformRevenue revenue, CancellationToken cancellationToken = default);
    Task SaveChangesAsync(CancellationToken cancellationToken = default);
}
