using Microsoft.EntityFrameworkCore;
using EcoCast.Domain.Entities;
using EcoCast.Domain.Interfaces;
using EcoCast.Infrastructure.Data;

namespace EcoCast.Infrastructure.Repositories;

public sealed class LiveRoomRepository(EcoCastDbContext dbContext) : ILiveRoomRepository
{
    public async Task<LiveRoom> CreateRoomAsync(LiveRoom room, CancellationToken cancellationToken = default)
    {
        await dbContext.LiveRooms.AddAsync(room, cancellationToken);
        await dbContext.SaveChangesAsync(cancellationToken);
        return room;
    }

    public async Task<LiveRoom?> StartRoomAsync(Guid roomId, CancellationToken cancellationToken = default)
    {
        var room = await dbContext.LiveRooms.SingleOrDefaultAsync(item => item.Id == roomId, cancellationToken);
        if (room is null) return null;
        room.Start();
        await dbContext.SaveChangesAsync(cancellationToken);
        return room;
    }

    public async Task<LiveRoom?> EndRoomAsync(Guid roomId, CancellationToken cancellationToken = default)
    {
        var room = await dbContext.LiveRooms.SingleOrDefaultAsync(item => item.Id == roomId, cancellationToken);
        if (room is null) return null;
        room.End();
        await dbContext.SaveChangesAsync(cancellationToken);
        return room;
    }

    public async Task<LiveRoomMember?> JoinRoomAsync(Guid roomId, Guid userId, string role, CancellationToken cancellationToken = default)
    {
        var existing = await dbContext.LiveRoomMembers.SingleOrDefaultAsync(item => item.RoomId == roomId && item.UserId == userId && item.LeftAt == null, cancellationToken);
        if (existing is not null) return existing;

        var member = new LiveRoomMember(roomId, userId, role);
        await dbContext.LiveRoomMembers.AddAsync(member, cancellationToken);
        await dbContext.SaveChangesAsync(cancellationToken);
        return member;
    }

    public async Task<LiveRoomMember?> LeaveRoomAsync(Guid roomId, Guid userId, CancellationToken cancellationToken = default)
    {
        var member = await dbContext.LiveRoomMembers.SingleOrDefaultAsync(item => item.RoomId == roomId && item.UserId == userId && item.LeftAt == null, cancellationToken);
        if (member is null) return null;

        member.Leave();
        await dbContext.SaveChangesAsync(cancellationToken);
        return member;
    }

    public Task<LiveRoom?> GetRoomAsync(Guid roomId, CancellationToken cancellationToken = default) =>
        dbContext.LiveRooms.AsNoTracking().SingleOrDefaultAsync(item => item.Id == roomId, cancellationToken);

    public async Task<IReadOnlyList<LiveRoom>> GetAllAsync(CancellationToken cancellationToken = default)
    {
        var rooms = await dbContext.LiveRooms.AsNoTracking().OrderByDescending(item => item.CreatedAt).ToListAsync(cancellationToken);
        return rooms;
    }

    public async Task<IReadOnlyList<LiveRoomMember>> GetMembersAsync(Guid roomId, CancellationToken cancellationToken = default)
    {
        var members = await dbContext.LiveRoomMembers.AsNoTracking().Where(item => item.RoomId == roomId && item.LeftAt == null).OrderBy(item => item.JoinedAt).ToListAsync(cancellationToken);
        return members;
    }

    public async Task<IReadOnlyList<LiveRoomMember>> GetListenersAsync(Guid roomId, CancellationToken cancellationToken = default)
    {
        var members = await dbContext.LiveRoomMembers.AsNoTracking().Where(item => item.RoomId == roomId && item.LeftAt == null && item.Role == "listener").ToListAsync(cancellationToken);
        return members;
    }

    public async Task<IReadOnlyList<LiveRoomMember>> GetSpeakersAsync(Guid roomId, CancellationToken cancellationToken = default)
    {
        var members = await dbContext.LiveRoomMembers.AsNoTracking().Where(item => item.RoomId == roomId && item.LeftAt == null && (item.Role == "host" || item.Role == "cohost" || item.Role == "speaker")).ToListAsync(cancellationToken);
        return members;
    }

    public async Task<IReadOnlyList<LiveRoomMessage>> GetMessagesAsync(Guid roomId, CancellationToken cancellationToken = default)
    {
        var messages = await dbContext.LiveRoomMessages.AsNoTracking().Where(item => item.RoomId == roomId && item.DeletedAt == null).OrderBy(item => item.CreatedAt).ToListAsync(cancellationToken);
        return messages;
    }

    public async Task<LiveRoomMember?> InviteCoHostAsync(Guid roomId, Guid userId, CancellationToken cancellationToken = default)
    {
        var member = await dbContext.LiveRoomMembers.SingleOrDefaultAsync(item => item.RoomId == roomId && item.UserId == userId, cancellationToken);
        if (member is null)
        {
            member = new LiveRoomMember(roomId, userId, "listener");
            await dbContext.LiveRoomMembers.AddAsync(member, cancellationToken);
        }

        member.UpdateRole("cohost");
        await dbContext.SaveChangesAsync(cancellationToken);
        return member;
    }

    public async Task<LiveRoomMember?> AcceptInviteAsync(Guid roomId, Guid userId, CancellationToken cancellationToken = default)
    {
        var member = await dbContext.LiveRoomMembers.SingleOrDefaultAsync(item => item.RoomId == roomId && item.UserId == userId, cancellationToken);
        if (member is null) return null;

        member.UpdateRole("speaker");
        await dbContext.SaveChangesAsync(cancellationToken);
        return member;
    }

    public async Task<LiveRoomMember?> RemoveSpeakerAsync(Guid roomId, Guid userId, CancellationToken cancellationToken = default)
    {
        var member = await dbContext.LiveRoomMembers.SingleOrDefaultAsync(item => item.RoomId == roomId && item.UserId == userId, cancellationToken);
        if (member is null) return null;

        member.UpdateRole("listener");
        await dbContext.SaveChangesAsync(cancellationToken);
        return member;
    }

    public async Task<LiveRoomMember?> KickUserAsync(Guid roomId, Guid userId, CancellationToken cancellationToken = default)
    {
        var member = await dbContext.LiveRoomMembers.SingleOrDefaultAsync(item => item.RoomId == roomId && item.UserId == userId && item.LeftAt == null, cancellationToken);
        if (member is null) return null;

        member.Leave();
        await dbContext.SaveChangesAsync(cancellationToken);
        return member;
    }

    public Task SaveChangesAsync(CancellationToken cancellationToken = default) => dbContext.SaveChangesAsync(cancellationToken);
}
