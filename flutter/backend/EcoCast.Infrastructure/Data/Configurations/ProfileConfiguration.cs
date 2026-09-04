using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using EcoCast.Domain.Entities;

namespace EcoCast.Infrastructure.Data.Configurations;

public sealed class ProfileConfiguration : IEntityTypeConfiguration<Profile>
{
    public void Configure(EntityTypeBuilder<Profile> builder)
    {
        builder.ToTable("profiles");
        builder.HasKey(profile => profile.Id);
        builder.Property(profile => profile.DisplayName).HasMaxLength(100).IsRequired();
        builder.Property(profile => profile.AvatarUrl).HasMaxLength(2_048);
        builder.Property(profile => profile.Bio).HasMaxLength(2_000);
        builder.Property(profile => profile.Country).HasMaxLength(100);
        builder.Property(profile => profile.Website).HasMaxLength(2_048);
        builder.HasIndex(profile => profile.UserId).IsUnique();
    }
}
