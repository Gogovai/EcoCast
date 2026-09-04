using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using EcoCast.Domain.Entities;

namespace EcoCast.Infrastructure.Data.Configurations;

public sealed class PodcastLikeConfiguration : IEntityTypeConfiguration<PodcastLike>
{
    public void Configure(EntityTypeBuilder<PodcastLike> builder)
    {
        builder.ToTable("podcast_likes");
        builder.HasKey(like => like.Id);
        builder.HasIndex(like => new { like.PodcastId, like.UserId }).IsUnique();
        builder.HasOne(like => like.Podcast)
            .WithMany()
            .HasForeignKey(like => like.PodcastId)
            .OnDelete(DeleteBehavior.Cascade);
    }
}
