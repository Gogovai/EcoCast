namespace EcoCast.Domain.Entities;

public sealed class LiveRoomMember : BaseEntity
{
    private LiveRoomMember()
    {
    }

    public LiveRoomMember(Guid roomId, Guid userId, string role, bool isMuted = false)
    {
        RoomId = roomId;
        UserId = userId;
        Role = role;
        IsMuted = isMuted;
        JoinedAt = DateTimeOffset.UtcNow;
    }

    public Guid RoomId { get; private set; }
    public Guid UserId { get; private set; }
    public string Role { get; private set; } = string.Empty;
    public DateTimeOffset JoinedAt { get; private set; }
    public DateTimeOffset? LeftAt { get; private set; }
    public bool IsMuted { get; private set; }

    public LiveRoom Room { get; private set; } = null!;
    public User User { get; private set; } = null!;

    public void Leave()
    {
        LeftAt = DateTimeOffset.UtcNow;
        UpdatedAt = DateTimeOffset.UtcNow;
    }

    public void UpdateRole(string role)
    {
        Role = role;
        UpdatedAt = DateTimeOffset.UtcNow;
    }

    public void SetMuted(bool isMuted)
    {
        IsMuted = isMuted;
        UpdatedAt = DateTimeOffset.UtcNow;
    }
}
