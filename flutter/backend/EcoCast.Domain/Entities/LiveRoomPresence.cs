namespace EcoCast.Domain.Entities;

public sealed class LiveRoomPresence
{
    private LiveRoomPresence()
    {
    }

    public LiveRoomPresence(Guid roomId, Guid userId, string status, string role)
    {
        RoomId = roomId;
        UserId = userId;
        Status = status;
        Role = role;
        JoinedAt = DateTimeOffset.UtcNow;
        LastSeen = DateTimeOffset.UtcNow;
    }

    public Guid RoomId { get; private set; }
    public Guid UserId { get; private set; }
    public string Status { get; private set; } = string.Empty;
    public string Role { get; private set; } = string.Empty;
    public DateTimeOffset JoinedAt { get; private set; }
    public DateTimeOffset LastSeen { get; private set; }

    public LiveRoom Room { get; private set; } = null!;
    public User User { get; private set; } = null!;

    public void UpdateStatus(string status)
    {
        Status = status;
        LastSeen = DateTimeOffset.UtcNow;
    }

    public void UpdateRole(string role)
    {
        Role = role;
        LastSeen = DateTimeOffset.UtcNow;
    }
}
