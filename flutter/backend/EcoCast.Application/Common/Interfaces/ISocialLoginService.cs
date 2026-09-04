using EcoCast.Application.Common.Models;

namespace EcoCast.Application.Common.Interfaces;

public interface ISocialLoginService
{
    Task<SocialIdentity> VerifyAsync(
        string provider,
        string idToken,
        CancellationToken cancellationToken = default);
}
