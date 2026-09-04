using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using EcoCast.Domain.Entities;

namespace EcoCast.Infrastructure.Data.Configurations;

public sealed class LiveRoomMemberConfiguration : IEntityTypeConfiguration<LiveRoomMember>
{
    public void Configure(EntityTypeBuilder<LiveRoomMember> builder)
    {
        builder.ToTable("live_room_members");
        builder.HasKey(member => member.Id);
        builder.Property(member => member.Role).HasMaxLength(20).IsRequired();
        builder.HasIndex(member => new { member.RoomId, member.UserId, member.LeftAt });
        builder.HasIndex(member => member.RoomId);
        builder.HasIndex(member => member.UserId);
        builder.HasOne(member => member.Room)
            .WithMany(room => room.Members)
            .HasForeignKey(member => member.RoomId)
            .OnDelete(DeleteBehavior.Cascade);
        builder.HasOne(member => member.User)
            .WithMany()
            .HasForeignKey(member => member.UserId)
            .OnDelete(DeleteBehavior.Cascade);
    }
}
