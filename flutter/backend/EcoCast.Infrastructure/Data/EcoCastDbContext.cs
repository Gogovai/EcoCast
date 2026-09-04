using Microsoft.EntityFrameworkCore;
using EcoCast.Domain.Entities;

namespace EcoCast.Infrastructure.Data;

public sealed class EcoCastDbContext(DbContextOptions<EcoCastDbContext> options) : DbContext(options)
{
    public DbSet<User> Users => Set<User>();
    public DbSet<Profile> Profiles => Set<Profile>();
    public DbSet<Role> Roles => Set<Role>();
    public DbSet<UserRole> UserRoles => Set<UserRole>();
    public DbSet<RefreshToken> RefreshTokens => Set<RefreshToken>();
    public DbSet<Podcast> Podcasts => Set<Podcast>();
    public DbSet<Episode> Episodes => Set<Episode>();
    public DbSet<PodcastLike> PodcastLikes => Set<PodcastLike>();
    public DbSet<PodcastComment> PodcastComments => Set<PodcastComment>();
    public DbSet<PodcastFollow> PodcastFollows => Set<PodcastFollow>();
    public DbSet<LiveRoom> LiveRooms => Set<LiveRoom>();
    public DbSet<LiveRoomMember> LiveRoomMembers => Set<LiveRoomMember>();
    public DbSet<LiveRoomMessage> LiveRoomMessages => Set<LiveRoomMessage>();
    public DbSet<LiveRoomReaction> LiveRoomReactions => Set<LiveRoomReaction>();
    public DbSet<LiveRoomAnalytics> LiveRoomAnalytics => Set<LiveRoomAnalytics>();
    public DbSet<LiveRoomPresence> LiveRoomPresence => Set<LiveRoomPresence>();
    public DbSet<CoinPackage> CoinPackages => Set<CoinPackage>();
    public DbSet<CoinBalance> CoinBalances => Set<CoinBalance>();
    public DbSet<GiftCatalogItem> GiftCatalogItems => Set<GiftCatalogItem>();
    public DbSet<GiftTransaction> GiftTransactions => Set<GiftTransaction>();
    public DbSet<CreatorWallet> CreatorWallets => Set<CreatorWallet>();
    public DbSet<WalletTransaction> WalletTransactions => Set<WalletTransaction>();
    public DbSet<WithdrawalRequest> Withdrawals => Set<WithdrawalRequest>();
    public DbSet<PlatformRevenue> PlatformRevenue => Set<PlatformRevenue>();

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        modelBuilder.HasDefaultSchema("public");
        modelBuilder.ApplyConfigurationsFromAssembly(typeof(EcoCastDbContext).Assembly);
        base.OnModelCreating(modelBuilder);
    }
}
