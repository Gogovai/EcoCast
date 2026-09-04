using MediatR;

namespace EcoCast.Application.Features.Payments.Commands;

public sealed record SendGiftCommand(Guid FromUserId, Guid CreatorId, Guid RoomId, Guid GiftId, int CoinCost, decimal PlatformCommissionRate) : IRequest<SendGiftResult>;

public sealed record SendGiftResult(bool Success, string Message, decimal CreatorShare, decimal PlatformShare);
