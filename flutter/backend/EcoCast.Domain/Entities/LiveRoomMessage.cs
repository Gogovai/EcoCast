namespace EcoCast.Domain.Entities;

public sealed class LiveRoomMessage : BaseEntity
{
    private LiveRoomMessage()
    {
    }

    public LiveRoomMessage(Guid roomId, Guid userId, string message, string messageType = "text")
    {
        RoomId = roomId;
        UserId = userId;
        Message = message;
        MessageType = messageType;
    }

    public Guid RoomId { get; private set; }
    public Guid UserId { get; private set; }
    public string Message { get; private set; } = string.Empty;
    public string MessageType { get; private set; } = "text";
    public DateTimeOffset? DeletedAt { get; private set; }

    public LiveRoom Room { get; private set; } = null!;
    public User User { get; private set; } = null!;

    public void Delete()
    {
        DeletedAt = DateTimeOffset.UtcNow;
        UpdatedAt = DateTimeOffset.UtcNow;
    }
}
