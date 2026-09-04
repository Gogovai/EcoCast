namespace EcoCast.Domain.Entities;

public sealed class LiveRoomReaction
{
    private LiveRoomReaction()
    {
    }

    public LiveRoomReaction(Guid roomId, Guid userId, string reactionType)
    {
        RoomId = roomId;
        UserId = userId;
        ReactionType = reactionType;
    }

    public Guid Id { get; private set; } = Guid.NewGuid();
    public Guid RoomId { get; private set; }
    public Guid UserId { get; private set; }
    public string ReactionType { get; private set; } = string.Empty;
    public DateTimeOffset CreatedAt { get; private set; } = DateTimeOffset.UtcNow;

    public LiveRoom Room { get; private set; } = null!;
    public User User { get; private set; } = null!;
}
