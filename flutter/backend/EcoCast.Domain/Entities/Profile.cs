namespace EcoCast.Domain.Entities;

public sealed class Profile : BaseEntity
{
    private Profile()
    {
    }

    public Profile(Guid userId, string displayName)
    {
        UserId = userId;
        DisplayName = displayName;
    }

    public Guid UserId { get; private set; }
    public string DisplayName { get; private set; } = string.Empty;
    public string? AvatarUrl { get; private set; }
    public string? Bio { get; private set; }
    public string? Country { get; private set; }
    public string? Website { get; private set; }

    public User User { get; private set; } = null!;
}
