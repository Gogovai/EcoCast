namespace EcoCast.Domain.Entities;

public sealed class CoinPackage : BaseEntity
{
    private CoinPackage()
    {
    }

    public CoinPackage(string name, int coinAmount, decimal priceAmount, string currency = "USD", string? description = null, string status = "active")
    {
        Name = name;
        CoinAmount = coinAmount;
        PriceAmount = priceAmount;
        Currency = currency;
        Description = description;
        Status = status;
    }

    public string Name { get; private set; } = string.Empty;
    public string? Description { get; private set; }
    public int CoinAmount { get; private set; }
    public decimal PriceAmount { get; private set; }
    public string Currency { get; private set; } = "USD";
    public string Status { get; private set; } = "active";
    public int SortOrder { get; private set; }
}

public sealed class CoinBalance : BaseEntity
{
    private CoinBalance()
    {
    }

    public CoinBalance(Guid userId)
    {
        UserId = userId;
    }

    public Guid UserId { get; private set; }
    public int Balance { get; private set; }
    public int TotalPurchased { get; private set; }
    public int TotalSpent { get; private set; }
    public string Currency { get; private set; } = "USD";
    public DateTimeOffset LastUpdatedAt { get; private set; } = DateTimeOffset.UtcNow;

    public void Credit(int amount)
    {
        Balance += amount;
        TotalPurchased += amount;
        LastUpdatedAt = DateTimeOffset.UtcNow;
        UpdatedAt = DateTimeOffset.UtcNow;
    }

    public bool TryDebit(int amount)
    {
        if (Balance < amount)
        {
            return false;
        }

        Balance -= amount;
        TotalSpent += amount;
        LastUpdatedAt = DateTimeOffset.UtcNow;
        UpdatedAt = DateTimeOffset.UtcNow;
        return true;
    }
}

public sealed class GiftCatalogItem : BaseEntity
{
    private GiftCatalogItem()
    {
    }

    public GiftCatalogItem(string name, string description, string icon, string animation, int coinCost, string rarity, string category, string status = "active")
    {
        Name = name;
        Description = description;
        Icon = icon;
        Animation = animation;
        CoinCost = coinCost;
        Rarity = rarity;
        Category = category;
        Status = status;
    }

    public string Name { get; private set; } = string.Empty;
    public string Description { get; private set; } = string.Empty;
    public string Icon { get; private set; } = string.Empty;
    public string Animation { get; private set; } = string.Empty;
    public int CoinCost { get; private set; }
    public string Rarity { get; private set; } = "common";
    public string Category { get; private set; } = "general";
    public string Status { get; private set; } = "active";
}

public sealed class GiftTransaction : BaseEntity
{
    private GiftTransaction()
    {
    }

    public GiftTransaction(Guid fromUserId, Guid creatorId, Guid giftId, Guid roomId, int coinCost, decimal creatorShare, decimal platformShare)
    {
        FromUserId = fromUserId;
        CreatorId = creatorId;
        GiftId = giftId;
        RoomId = roomId;
        CoinCost = coinCost;
        CreatorShare = creatorShare;
        PlatformShare = platformShare;
        Status = "completed";
    }

    public Guid FromUserId { get; private set; }
    public Guid CreatorId { get; private set; }
    public Guid GiftId { get; private set; }
    public Guid RoomId { get; private set; }
    public int CoinCost { get; private set; }
    public decimal CreatorShare { get; private set; }
    public decimal PlatformShare { get; private set; }
    public string Status { get; private set; } = "completed";
}

public sealed class CreatorWallet : BaseEntity
{
    private CreatorWallet()
    {
    }

    public CreatorWallet(Guid creatorId)
    {
        CreatorId = creatorId;
    }

    public Guid CreatorId { get; private set; }
    public decimal AvailableBalance { get; private set; }
    public decimal PendingBalance { get; private set; }
    public decimal LifetimeEarnings { get; private set; }
    public decimal TodayEarnings { get; private set; }
    public decimal WeeklyEarnings { get; private set; }
    public decimal MonthlyEarnings { get; private set; }
    public int TotalGifts { get; private set; }
    public string? TopGift { get; private set; }

    public void Credit(decimal amount, string? giftName = null)
    {
        AvailableBalance += amount;
        LifetimeEarnings += amount;
        TodayEarnings += amount;
        WeeklyEarnings += amount;
        MonthlyEarnings += amount;
        TotalGifts += giftName is null ? 0 : 1;
        TopGift ??= giftName;
        UpdatedAt = DateTimeOffset.UtcNow;
    }

    public void QueueWithdrawal(decimal amount)
    {
        PendingBalance += amount;
        AvailableBalance -= amount;
        UpdatedAt = DateTimeOffset.UtcNow;
    }

    public void ReleaseWithdrawal(decimal amount)
    {
        PendingBalance -= amount;
        UpdatedAt = DateTimeOffset.UtcNow;
    }
}

public sealed class WalletTransaction : BaseEntity
{
    private WalletTransaction()
    {
    }

    public WalletTransaction(Guid walletId, Guid actorId, string transactionType, decimal amount, string description, string status = "completed")
    {
        WalletId = walletId;
        ActorId = actorId;
        TransactionType = transactionType;
        Amount = amount;
        Description = description;
        Status = status;
    }

    public Guid WalletId { get; private set; }
    public Guid ActorId { get; private set; }
    public string TransactionType { get; private set; } = string.Empty;
    public decimal Amount { get; private set; }
    public string Description { get; private set; } = string.Empty;
    public string Status { get; private set; } = "completed";
}

public sealed class WithdrawalRequest : BaseEntity
{
    private WithdrawalRequest()
    {
    }

    public WithdrawalRequest(Guid creatorId, Guid walletId, decimal amount, string? note = null)
    {
        CreatorId = creatorId;
        WalletId = walletId;
        Amount = amount;
        Note = note;
        Status = "pending";
    }

    public Guid CreatorId { get; private set; }
    public Guid WalletId { get; private set; }
    public decimal Amount { get; private set; }
    public string Status { get; private set; } = string.Empty;
    public string? Note { get; private set; }
    public DateTimeOffset? ReviewedAt { get; private set; }
    public string? ReviewNote { get; private set; }

    public void Approve(string? reviewNote = null)
    {
        Status = "approved";
        ReviewedAt = DateTimeOffset.UtcNow;
        ReviewNote = reviewNote;
        UpdatedAt = DateTimeOffset.UtcNow;
    }

    public void Reject(string? reviewNote = null)
    {
        Status = "rejected";
        ReviewedAt = DateTimeOffset.UtcNow;
        ReviewNote = reviewNote;
        UpdatedAt = DateTimeOffset.UtcNow;
    }
}

public sealed class PlatformRevenue : BaseEntity
{
    private PlatformRevenue()
    {
    }

    public PlatformRevenue(Guid transactionId, decimal amount, string sourceType)
    {
        TransactionId = transactionId;
        Amount = amount;
        SourceType = sourceType;
    }

    public Guid TransactionId { get; private set; }
    public decimal Amount { get; private set; }
    public string SourceType { get; private set; } = string.Empty;
}
