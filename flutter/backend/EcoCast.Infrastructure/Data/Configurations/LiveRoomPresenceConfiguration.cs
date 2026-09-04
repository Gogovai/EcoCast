using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using EcoCast.Domain.Entities;

namespace EcoCast.Infrastructure.Data.Configurations;

public sealed class LiveRoomPresenceConfiguration : IEntityTypeConfiguration<LiveRoomPresence>
{
    public void Configure(EntityTypeBuilder<LiveRoomPresence> builder)
    {
        builder.ToTable("live_room_presence");
        builder.HasKey(presence => new { presence.RoomId, presence.UserId });
        builder.Property(presence => presence.Status).HasMaxLength(20).IsRequired();
        builder.Property(presence => presence.Role).HasMaxLength(20).IsRequired();
        builder.HasIndex(presence => presence.RoomId);
        builder.HasIndex(presence => presence.LastSeen);
        builder.HasOne(presence => presence.Room)
            .WithMany()
            .HasForeignKey(presence => presence.RoomId)
            .OnDelete(DeleteBehavior.Cascade);
        builder.HasOne(presence => presence.User)
            .WithMany()
            .HasForeignKey(presence => presence.UserId)
            .OnDelete(DeleteBehavior.Cascade);
    }
}
