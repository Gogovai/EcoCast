using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using EcoCast.Domain.Entities;

namespace EcoCast.Infrastructure.Data.Configurations;

public sealed class LiveRoomConfiguration : IEntityTypeConfiguration<LiveRoom>
{
    public void Configure(EntityTypeBuilder<LiveRoom> builder)
    {
        builder.ToTable("live_audio_rooms");
        builder.HasKey(room => room.Id);
        builder.Property(room => room.Title).HasMaxLength(140).IsRequired();
        builder.Property(room => room.Description).HasMaxLength(2_000);
        builder.Property(room => room.Category).HasMaxLength(100).IsRequired();
        builder.Property(room => room.Language).HasMaxLength(20).IsRequired();
        builder.Property(room => room.CoverImageUrl).HasMaxLength(2_048);
        builder.Property(room => room.Status).HasMaxLength(20).IsRequired();
        builder.Property(room => room.IsRecording).IsRequired();
        builder.Property(room => room.SaveAsPodcast).IsRequired();
        builder.HasIndex(room => room.HostCreatorId);
        builder.HasIndex(room => room.Status);
        builder.HasIndex(room => room.CreatedAt);
        builder.HasOne(room => room.Host)
            .WithMany()
            .HasForeignKey(room => room.HostCreatorId)
            .OnDelete(DeleteBehavior.Cascade);
    }
}
