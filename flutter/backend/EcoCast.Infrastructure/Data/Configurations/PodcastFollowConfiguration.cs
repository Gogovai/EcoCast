using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using EcoCast.Domain.Entities;

namespace EcoCast.Infrastructure.Data.Configurations;

public sealed class PodcastFollowConfiguration : IEntityTypeConfiguration<PodcastFollow>
{
    public void Configure(EntityTypeBuilder<PodcastFollow> builder)
    {
        builder.ToTable("podcast_follows");
        builder.HasKey(follow => follow.Id);
        builder.HasIndex(follow => new { follow.PodcastId, follow.UserId }).IsUnique();
        builder.HasOne(follow => follow.Podcast)
            .WithMany()
            .HasForeignKey(follow => follow.PodcastId)
            .OnDelete(DeleteBehavior.Cascade);
    }
}
