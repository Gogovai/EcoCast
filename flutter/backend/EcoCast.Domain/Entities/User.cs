namespace EcoCast.Domain.Entities;

public sealed class User : BaseEntity
{
    private User()
    {
    }

    public User(string email, string username, string passwordHash)
    {
        Email = email;
        Username = username;
        PasswordHash = passwordHash;
    }

    public string Email { get; private set; } = string.Empty;
    public string Username { get; private set; } = string.Empty;
    public string PasswordHash { get; private set; } = string.Empty;
    public bool IsEmailVerified { get; private set; }
    public bool IsActive { get; private set; } = true;

    public Profile? Profile { get; private set; }
    public ICollection<UserRole> UserRoles { get; private set; } = new List<UserRole>();
    public ICollection<RefreshToken> RefreshTokens { get; private set; } = new List<RefreshToken>();

    public void AttachProfile(Profile profile) => Profile = profile;
    public void VerifyEmail() => IsEmailVerified = true;
    public void Deactivate() => IsActive = false;
}
