using MediatR;
using EcoCast.Application.Features.Payments.Commands;
using EcoCast.Domain.Entities;
using EcoCast.Domain.Interfaces;
using Serilog;

namespace EcoCast.Application.Features.Payments.Handlers;

public sealed class RequestWithdrawalCommandHandler(ICreatorEconomyRepository repository) : IRequestHandler<RequestWithdrawalCommand, RequestWithdrawalResult>
{
    public async Task<RequestWithdrawalResult> Handle(RequestWithdrawalCommand request, CancellationToken cancellationToken)
    {
        var wallet = await repository.GetCreatorWalletAsync(request.CreatorId, cancellationToken);
        if (wallet is null || wallet.AvailableBalance < request.Amount)
        {
            return new RequestWithdrawalResult(false, "Insufficient available balance.");
        }

        wallet.QueueWithdrawal(request.Amount);
        var withdrawal = new WithdrawalRequest(request.CreatorId, request.WalletId, request.Amount, request.Note);
        await repository.AddWithdrawalAsync(withdrawal, cancellationToken);
        await repository.AddOrUpdateCreatorWalletAsync(wallet, cancellationToken);
        await repository.SaveChangesAsync(cancellationToken);
        Log.Information("Withdrawal requested {WithdrawalId} creator={Creator} amount={Amount}", withdrawal.Id, request.CreatorId, request.Amount);

        return new RequestWithdrawalResult(true, "Withdrawal requested.");
    }
}
