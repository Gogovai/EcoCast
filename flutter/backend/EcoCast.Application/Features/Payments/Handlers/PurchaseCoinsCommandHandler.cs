using MediatR;
using EcoCast.Application.Features.Payments.Commands;
using EcoCast.Domain.Entities;
using EcoCast.Domain.Interfaces;
using Serilog;

namespace EcoCast.Application.Features.Payments.Handlers;

public sealed class PurchaseCoinsCommandHandler(ICreatorEconomyRepository repository) : IRequestHandler<PurchaseCoinsCommand, PurchaseCoinsResult>
{
    public async Task<PurchaseCoinsResult> Handle(PurchaseCoinsCommand request, CancellationToken cancellationToken)
    {
        var balance = await repository.GetCoinBalanceAsync(request.UserId, cancellationToken);
        if (balance is null)
        {
            balance = new CoinBalance(request.UserId);
            await repository.AddCoinBalanceAsync(balance, cancellationToken);
        }

        var packages = await repository.GetCoinPackagesAsync(cancellationToken);
        var package = packages.SingleOrDefault(item => item.Id == request.PackageId);
        if (package is null)
        {
            return new PurchaseCoinsResult(false, "Coin package not found.", 0);
        }

        balance.Credit(package.CoinAmount);
        await repository.SaveChangesAsync(cancellationToken);
        Log.Information("User {UserId} purchased {Coins} coins from package {PackageId}", request.UserId, package.CoinAmount, package.Id);

        return new PurchaseCoinsResult(true, "Coins purchased.", package.CoinAmount);
    }
}
