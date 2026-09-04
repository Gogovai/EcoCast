using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using EcoCast.Domain.Entities;

namespace EcoCast.Infrastructure.Data.Configurations;

public sealed class PodcastConfiguration : IEntityTypeConfiguration<Podcast>
{
    public void Configure(EntityTypeBuilder<Podcast> builder)
    {
        builder.ToTable("podcasts");
        builder.HasKey(podcast => podcast.Id);
        builder.Property(podcast => podcast.Title).HasMaxLength(120).IsRequired();
        builder.Property(podcast => podcast.Description).HasMaxLength(2_000);
        builder.Property(podcast => podcast.Category).HasMaxLength(100).IsRequired();
        builder.Property(podcast => podcast.Language).HasMaxLength(20).IsRequired();
        builder.Property(podcast => podcast.Country).HasMaxLength(100);
        builder.Property(podcast => podcast.CoverImageUrl).HasMaxLength(2_048);
        builder.Property(podcast => podcast.BannerImageUrl).HasMaxLength(2_048);
        builder.Property(podcast => podcast.FollowersCount).IsRequired();
        builder.Property(podcast => podcast.EpisodeCount).IsRequired();
        builder.Property(podcast => podcast.TotalPlays).IsRequired();
        builder.HasIndex(podcast => podcast.CreatorId);
        builder.HasIndex(podcast => new { podcast.IsPublic, podcast.CreatedAt });
        builder.HasOne(podcast => podcast.Creator)
            .WithMany()
            .HasForeignKey(podcast => podcast.CreatorId)
            .OnDelete(DeleteBehavior.Cascade);
    }
}
