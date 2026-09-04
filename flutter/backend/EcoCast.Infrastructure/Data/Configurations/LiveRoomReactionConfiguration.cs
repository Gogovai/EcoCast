using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using EcoCast.Domain.Entities;

namespace EcoCast.Infrastructure.Data.Configurations;

public sealed class LiveRoomReactionConfiguration : IEntityTypeConfiguration<LiveRoomReaction>
{
    public void Configure(EntityTypeBuilder<LiveRoomReaction> builder)
    {
        builder.ToTable("live_room_reactions");
        builder.HasKey(reaction => reaction.Id);
        builder.Property(reaction => reaction.ReactionType).HasMaxLength(40).IsRequired();
        builder.HasIndex(reaction => reaction.RoomId);
        builder.HasIndex(reaction => reaction.CreatedAt);
        builder.HasOne(reaction => reaction.Room)
            .WithMany()
            .HasForeignKey(reaction => reaction.RoomId)
            .OnDelete(DeleteBehavior.Cascade);
        builder.HasOne(reaction => reaction.User)
            .WithMany()
            .HasForeignKey(reaction => reaction.UserId)
            .OnDelete(DeleteBehavior.Cascade);
    }
}
