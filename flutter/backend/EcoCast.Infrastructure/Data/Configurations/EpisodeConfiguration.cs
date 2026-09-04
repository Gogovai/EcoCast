using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using EcoCast.Domain.Entities;

namespace EcoCast.Infrastructure.Data.Configurations;

public sealed class EpisodeConfiguration : IEntityTypeConfiguration<Episode>
{
    public void Configure(EntityTypeBuilder<Episode> builder)
    {
        builder.ToTable("episodes");
        builder.HasKey(episode => episode.Id);
        builder.Property(episode => episode.Title).HasMaxLength(150).IsRequired();
        builder.Property(episode => episode.Description).HasMaxLength(3_000);
        builder.Property(episode => episode.EpisodeNumber).IsRequired();
        builder.Property(episode => episode.SeasonNumber).IsRequired();
        builder.Property(episode => episode.Duration).IsRequired();
        builder.Property(episode => episode.AudioUrl).HasMaxLength(2_048).IsRequired();
        builder.Property(episode => episode.ThumbnailUrl).HasMaxLength(2_048);
        builder.Property(episode => episode.Status).HasMaxLength(30).IsRequired();
        builder.Property(episode => episode.PlayCount).IsRequired();
        builder.HasIndex(episode => episode.PodcastId);
        builder.HasIndex(episode => new { episode.PodcastId, episode.SeasonNumber, episode.EpisodeNumber }).IsUnique();
        builder.HasIndex(episode => new { episode.IsPublished, episode.PublishedAt });
        builder.HasOne(episode => episode.Podcast)
            .WithMany(podcast => podcast.Episodes)
            .HasForeignKey(episode => episode.PodcastId)
            .OnDelete(DeleteBehavior.Cascade);
    }
}
