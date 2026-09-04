namespace EcoCast.Domain.Entities;

public sealed class Role : BaseEntity
{
    private Role()
    {
    }

    public Role(string name)
    {
        Name = name;
    }

    public string Name { get; private set; } = string.Empty;
    public ICollection<UserRole> UserRoles { get; private set; } = new List<UserRole>();
}
