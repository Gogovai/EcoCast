using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using EcoCast.Domain.Entities;

namespace EcoCast.Infrastructure.Data.Configurations;

public sealed class PodcastCommentConfiguration : IEntityTypeConfiguration<PodcastComment>
{
    public void Configure(EntityTypeBuilder<PodcastComment> builder)
    {
        builder.ToTable("podcast_comments");
        builder.HasKey(comment => comment.Id);
        builder.Property(comment => comment.Text).HasMaxLength(2_000).IsRequired();
        builder.HasIndex(comment => comment.PodcastId);
        builder.HasOne(comment => comment.Podcast)
            .WithMany()
            .HasForeignKey(comment => comment.PodcastId)
            .OnDelete(DeleteBehavior.Cascade);
    }
}
