using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using EcoCast.Domain.Entities;

namespace EcoCast.Infrastructure.Data.Configurations;

public sealed class LiveRoomAnalyticsConfiguration : IEntityTypeConfiguration<LiveRoomAnalytics>
{
    public void Configure(EntityTypeBuilder<LiveRoomAnalytics> builder)
    {
        builder.ToTable("live_room_analytics");
        builder.HasKey(analytics => analytics.RoomId);
        builder.Property(analytics => analytics.EngagementScore).HasPrecision(12, 2);
        builder.HasOne(analytics => analytics.Room)
            .WithMany()
            .HasForeignKey(analytics => analytics.RoomId)
            .OnDelete(DeleteBehavior.Cascade);
    }
}
