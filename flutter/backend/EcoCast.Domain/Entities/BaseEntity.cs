using EcoCast.Domain.Interfaces;

namespace EcoCast.Domain.Entities;

public abstract class BaseEntity : IAuditableEntity
{
    public Guid Id { get; protected init; } = Guid.NewGuid();
    public DateTimeOffset CreatedAt { get; protected init; } = DateTimeOffset.UtcNow;
    public DateTimeOffset? UpdatedAt { get; protected set; }
}
