using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using EcoCast.Domain.Entities;

namespace EcoCast.Infrastructure.Data.Configurations;

public sealed class LiveRoomMessageConfiguration : IEntityTypeConfiguration<LiveRoomMessage>
{
    public void Configure(EntityTypeBuilder<LiveRoomMessage> builder)
    {
        builder.ToTable("live_room_messages");
        builder.HasKey(message => message.Id);
        builder.Property(message => message.Message).HasMaxLength(2_000).IsRequired();
        builder.Property(message => message.MessageType).HasMaxLength(20).IsRequired();
        builder.HasIndex(message => message.RoomId);
        builder.HasIndex(message => message.CreatedAt);
        builder.HasOne(message => message.Room)
            .WithMany(room => room.Messages)
            .HasForeignKey(message => message.RoomId)
            .OnDelete(DeleteBehavior.Cascade);
        builder.HasOne(message => message.User)
            .WithMany()
            .HasForeignKey(message => message.UserId)
            .OnDelete(DeleteBehavior.Cascade);
    }
}
