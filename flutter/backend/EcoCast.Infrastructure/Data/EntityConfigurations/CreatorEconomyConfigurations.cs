using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using EcoCast.Domain.Entities;

namespace EcoCast.Infrastructure.Data.EntityConfigurations;

public sealed class CoinPackageConfiguration : IEntityTypeConfiguration<CoinPackage>
{
    public void Configure(EntityTypeBuilder<CoinPackage> builder)
    {
        builder.ToTable("coin_packages");
        builder.HasKey(item => item.Id);
        builder.Property(item => item.Name).IsRequired().HasMaxLength(120);
        builder.Property(item => item.Currency).HasMaxLength(8);
        builder.Property(item => item.Status).HasMaxLength(30);
        builder.HasIndex(item => item.Status);
    }
}

public sealed class CoinBalanceConfiguration : IEntityTypeConfiguration<CoinBalance>
{
    public void Configure(EntityTypeBuilder<CoinBalance> builder)
    {
        builder.ToTable("coins");
        builder.HasKey(item => item.Id);
        builder.HasIndex(item => item.UserId).IsUnique();
    }
}

public sealed class GiftCatalogItemConfiguration : IEntityTypeConfiguration<GiftCatalogItem>
{
    public void Configure(EntityTypeBuilder<GiftCatalogItem> builder)
    {
        builder.ToTable("gift_catalog");
        builder.HasKey(item => item.Id);
        builder.Property(item => item.Name).IsRequired().HasMaxLength(120);
        builder.Property(item => item.Status).HasMaxLength(30);
        builder.Property(item => item.Rarity).HasMaxLength(30);
        builder.Property(item => item.Category).HasMaxLength(50);
        builder.HasIndex(item => new { item.Status, item.Category });
    }
}

public sealed class GiftTransactionConfiguration : IEntityTypeConfiguration<GiftTransaction>
{
    public void Configure(EntityTypeBuilder<GiftTransaction> builder)
    {
        builder.ToTable("gift_transactions");
        builder.HasKey(item => item.Id);
        builder.HasIndex(item => item.CreatorId);
        builder.HasIndex(item => item.RoomId);
        builder.HasIndex(item => item.Status);
    }
}

public sealed class CreatorWalletConfiguration : IEntityTypeConfiguration<CreatorWallet>
{
    public void Configure(EntityTypeBuilder<CreatorWallet> builder)
    {
        builder.ToTable("creator_wallets");
        builder.HasKey(item => item.Id);
        builder.HasIndex(item => item.CreatorId).IsUnique();
    }
}

public sealed class WalletTransactionConfiguration : IEntityTypeConfiguration<WalletTransaction>
{
    public void Configure(EntityTypeBuilder<WalletTransaction> builder)
    {
        builder.ToTable("wallet_transactions");
        builder.HasKey(item => item.Id);
        builder.HasIndex(item => item.WalletId);
        builder.HasIndex(item => item.TransactionType);
    }
}

public sealed class WithdrawalRequestConfiguration : IEntityTypeConfiguration<WithdrawalRequest>
{
    public void Configure(EntityTypeBuilder<WithdrawalRequest> builder)
    {
        builder.ToTable("withdrawals");
        builder.HasKey(item => item.Id);
        builder.HasIndex(item => item.CreatorId);
        builder.HasIndex(item => item.Status);
    }
}

public sealed class PlatformRevenueConfiguration : IEntityTypeConfiguration<PlatformRevenue>
{
    public void Configure(EntityTypeBuilder<PlatformRevenue> builder)
    {
        builder.ToTable("platform_revenue");
        builder.HasKey(item => item.Id);
        builder.HasIndex(item => item.TransactionId).IsUnique();
    }
}
