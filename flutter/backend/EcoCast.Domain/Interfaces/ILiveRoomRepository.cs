using EcoCast.Domain.Entities;

namespace EcoCast.Domain.Interfaces;

public interface ILiveRoomRepository
{
    Task<LiveRoom> CreateRoomAsync(LiveRoom room, CancellationToken cancellationToken = default);
    Task<LiveRoom?> StartRoomAsync(Guid roomId, CancellationToken cancellationToken = default);
    Task<LiveRoom?> EndRoomAsync(Guid roomId, CancellationToken cancellationToken = default);
    Task<LiveRoomMember?> JoinRoomAsync(Guid roomId, Guid userId, string role, CancellationToken cancellationToken = default);
    Task<LiveRoomMember?> LeaveRoomAsync(Guid roomId, Guid userId, CancellationToken cancellationToken = default);
    Task<LiveRoom?> GetRoomAsync(Guid roomId, CancellationToken cancellationToken = default);
    Task<IReadOnlyList<LiveRoom>> GetAllAsync(CancellationToken cancellationToken = default);
    Task<IReadOnlyList<LiveRoomMember>> GetMembersAsync(Guid roomId, CancellationToken cancellationToken = default);
    Task<IReadOnlyList<LiveRoomMember>> GetListenersAsync(Guid roomId, CancellationToken cancellationToken = default);
    Task<IReadOnlyList<LiveRoomMember>> GetSpeakersAsync(Guid roomId, CancellationToken cancellationToken = default);
    Task<IReadOnlyList<LiveRoomMessage>> GetMessagesAsync(Guid roomId, CancellationToken cancellationToken = default);
    Task<LiveRoomMember?> InviteCoHostAsync(Guid roomId, Guid userId, CancellationToken cancellationToken = default);
    Task<LiveRoomMember?> AcceptInviteAsync(Guid roomId, Guid userId, CancellationToken cancellationToken = default);
    Task<LiveRoomMember?> RemoveSpeakerAsync(Guid roomId, Guid userId, CancellationToken cancellationToken = default);
    Task<LiveRoomMember?> KickUserAsync(Guid roomId, Guid userId, CancellationToken cancellationToken = default);
    Task SaveChangesAsync(CancellationToken cancellationToken = default);
}
