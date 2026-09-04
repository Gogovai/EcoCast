using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Design;

namespace EcoCast.Infrastructure.Data;

public sealed class DesignTimeDbContextFactory : IDesignTimeDbContextFactory<EcoCastDbContext>
{
    public EcoCastDbContext CreateDbContext(string[] args)
    {
        var optionsBuilder = new DbContextOptionsBuilder<EcoCastDbContext>();
        optionsBuilder.UseNpgsql(
            "Host=localhost;Port=5432;Database=ecocast;Username=ecocast;Password=change-me-local-only",
            options => options.MigrationsAssembly(typeof(DesignTimeDbContextFactory).Assembly.FullName));
        return new EcoCastDbContext(optionsBuilder.Options);
    }
}
