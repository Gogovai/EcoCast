using MediatR;

namespace EcoCast.Application.Features.Payments.Commands;

public sealed record RequestWithdrawalCommand(Guid CreatorId, Guid WalletId, decimal Amount, string? Note) : IRequest<RequestWithdrawalResult>;

public sealed record RequestWithdrawalResult(bool Success, string Message);
