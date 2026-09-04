using MediatR;

namespace EcoCast.Application.Features.Payments.Commands;

public sealed record PurchaseCoinsCommand(Guid UserId, Guid PackageId) : IRequest<PurchaseCoinsResult>;

public sealed record PurchaseCoinsResult(bool Success, string Message, int CoinAmount);
