using System.Collections.Concurrent;
using Microsoft.Extensions.Options;
using Microsoft.IdentityModel.JsonWebTokens;
using Microsoft.IdentityModel.Tokens;
using EcoCast.Application.Common.Interfaces;
using EcoCast.Application.Common.Models;
using EcoCast.Infrastructure.Security;
using ApplicationException = EcoCast.Shared.Exceptions.ApplicationException;

namespace EcoCast.Infrastructure.Services;

public sealed class SocialLoginService : ISocialLoginService
{
    private const string GoogleJwksUrl = "https://www.googleapis.com/oauth2/v3/certs";
    private const string AppleJwksUrl = "https://appleid.apple.com/auth/keys";
    private static readonly TimeSpan KeySetCacheDuration = TimeSpan.FromHours(24);
    private static readonly ConcurrentDictionary<string, CachedKeySet> KeySetCache = new();

    private readonly HttpClient httpClient;
    private readonly SocialAuthOptions options;

    public SocialLoginService(HttpClient httpClient, IOptions<SocialAuthOptions> options)
    {
        this.httpClient = httpClient;
        this.options = options.Value;
    }

    public async Task<SocialIdentity> VerifyAsync(
        string provider,
        string idToken,
        CancellationToken cancellationToken = default)
    {
        var normalizedProvider = provider.Trim().ToLowerInvariant();
        return normalizedProvider switch
        {
            "google" => await VerifyGoogleAsync(idToken, cancellationToken),
            "apple" => await VerifyAppleAsync(idToken, cancellationToken),
            _ => throw new ApplicationException(
                $"Unsupported social provider '{provider}'. Supported providers: google, apple.")
        };
    }

    private Task<SocialIdentity> VerifyGoogleAsync(string idToken, CancellationToken cancellationToken) =>
        VerifyTokenAsync(
            "google",
            idToken,
            GoogleJwksUrl,
            ["https://accounts.google.com", "accounts.google.com"],
            options.GoogleClientId,
            cancellationToken);

    private Task<SocialIdentity> VerifyAppleAsync(string idToken, CancellationToken cancellationToken) =>
        VerifyTokenAsync(
            "apple",
            idToken,
            AppleJwksUrl,
            ["https://appleid.apple.com"],
            options.AppleServiceId,
            cancellationToken);

    private async Task<SocialIdentity> VerifyTokenAsync(
        string provider,
        string idToken,
        string jwksUrl,
        IReadOnlyCollection<string> validIssuers,
        string expectedAudience,
        CancellationToken cancellationToken)
    {
        if (string.IsNullOrWhiteSpace(idToken))
        {
            throw new ApplicationException("The social identity token is required.");
        }

        // Fail closed: without a configured audience this provider cannot be
        // validated safely, so surface the misconfiguration instead of
        // accepting tokens issued for another application.
        if (string.IsNullOrWhiteSpace(expectedAudience))
        {
            throw new ApplicationException(
                $"Social login for '{provider}' is not configured. Set the matching Auth client ID/server setting on the API.");
        }

        var keySet = await GetKeySetAsync(jwksUrl, cancellationToken);
        var validationParameters = new TokenValidationParameters
        {
            ValidateIssuer = true,
            ValidIssuers = validIssuers,
            ValidateAudience = true,
            ValidAudience = expectedAudience,
            ValidateIssuerSigningKey = true,
            IssuerSigningKeys = keySet.Keys,
            ValidateLifetime = true,
            ClockSkew = TimeSpan.FromMinutes(2),
            RequireSignedTokens = true,
        };

        TokenValidationResult result;
        try
        {
            result = await new JsonWebTokenHandler().ValidateTokenAsync(idToken, validationParameters);
        }
        catch (Exception exception)
        {
            throw new UnauthorizedAccessException(
                "The social identity token could not be verified.", exception);
        }

        if (!result.IsValid || result.SecurityToken is not JsonWebToken jwt)
        {
            throw new UnauthorizedAccessException(
                "The social identity token is invalid or expired.");
        }

        var subject = jwt.Subject;
        var email = GetClaimValue(jwt, "email");
        var name = GetClaimValue(jwt, "name");
        if (string.IsNullOrWhiteSpace(subject) || string.IsNullOrWhiteSpace(email))
        {
            throw new UnauthorizedAccessException(
                "The social identity token did not contain a user identifier and email.");
        }

        return new SocialIdentity(provider, subject, email, name);
    }

    private async Task<JsonWebKeySet> GetKeySetAsync(string url, CancellationToken cancellationToken)
    {
        if (KeySetCache.TryGetValue(url, out var cached)
            && DateTimeOffset.UtcNow - cached.FetchedAt < KeySetCacheDuration)
        {
            return cached.Keys;
        }

        var json = await httpClient.GetStringAsync(url, cancellationToken);
        var keySet = new JsonWebKeySet(json);
        KeySetCache[url] = new CachedKeySet(keySet, DateTimeOffset.UtcNow);
        return keySet;
    }

    private static string? GetClaimValue(JsonWebToken token, string type) =>
        token.Claims.FirstOrDefault(claim => claim.Type == type)?.Value;

    private sealed record CachedKeySet(JsonWebKeySet Keys, DateTimeOffset FetchedAt);
}
