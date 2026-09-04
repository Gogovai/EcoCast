namespace EcoCast.Infrastructure.Security;

public sealed class SocialAuthOptions
{
    public const string SectionName = "Auth";

    public string GoogleClientId { get; set; } = string.Empty;
    public string AppleServiceId { get; set; } = string.Empty;
}
