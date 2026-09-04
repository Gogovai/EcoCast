using MediatR;
using EcoCast.Application.Common.Interfaces;
using EcoCast.Application.Features.Authentication.Commands;

namespace EcoCast.Application.Features.Authentication.Handlers;

public sealed class LogoutUserCommandHandler(IIdentityStore identityStore)
    : IRequestHandler<LogoutUserCommand, Unit>
{
    public async Task<Unit> Handle(LogoutUserCommand command, CancellationToken cancellationToken)
    {
        var token = await identityStore.FindRefreshTokenAsync(
            command.Request.RefreshToken,
            cancellationToken);

        if (token is not null && token.UserId == command.UserId && token.IsActive(DateTimeOffset.UtcNow))
        {
            await identityStore.RevokeRefreshTokenAsync(token, DateTimeOffset.UtcNow, cancellationToken);
            await identityStore.SaveChangesAsync(cancellationToken);
        }

        return Unit.Value;
    }
}
