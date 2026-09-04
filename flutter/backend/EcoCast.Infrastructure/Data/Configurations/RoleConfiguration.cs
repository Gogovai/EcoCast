using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using EcoCast.Domain.Entities;

namespace EcoCast.Infrastructure.Data.Configurations;

public sealed class RoleConfiguration : IEntityTypeConfiguration<Role>
{
    public static readonly Guid AdminRoleId = new("a7c1c5a1-8b77-4a06-8d19-9e780eeb0001");
    public static readonly Guid CreatorRoleId = new("a7c1c5a1-8b77-4a06-8d19-9e780eeb0002");
    public static readonly Guid ListenerRoleId = new("a7c1c5a1-8b77-4a06-8d19-9e780eeb0003");
    public static readonly Guid ModeratorRoleId = new("a7c1c5a1-8b77-4a06-8d19-9e780eeb0004");

    public void Configure(EntityTypeBuilder<Role> builder)
    {
        builder.ToTable("roles");
        builder.HasKey(role => role.Id);
        builder.Property(role => role.Name).HasMaxLength(50).IsRequired();
        builder.HasIndex(role => role.Name).IsUnique();
        builder.HasData(
            new { Id = AdminRoleId, Name = "Admin", CreatedAt = new DateTimeOffset(2026, 1, 1, 0, 0, 0, TimeSpan.Zero), UpdatedAt = (DateTimeOffset?)null },
            new { Id = CreatorRoleId, Name = "Creator", CreatedAt = new DateTimeOffset(2026, 1, 1, 0, 0, 0, TimeSpan.Zero), UpdatedAt = (DateTimeOffset?)null },
            new { Id = ListenerRoleId, Name = "Listener", CreatedAt = new DateTimeOffset(2026, 1, 1, 0, 0, 0, TimeSpan.Zero), UpdatedAt = (DateTimeOffset?)null },
            new { Id = ModeratorRoleId, Name = "Moderator", CreatedAt = new DateTimeOffset(2026, 1, 1, 0, 0, 0, TimeSpan.Zero), UpdatedAt = (DateTimeOffset?)null });
    }
}
