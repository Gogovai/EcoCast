using Microsoft.Extensions.Diagnostics.HealthChecks;

namespace EcoCast.API.HealthChecks;

public sealed class ServiceHealthCheck : IHealthCheck
{
    public Task<HealthCheckResult> CheckHealthAsync(
        HealthCheckContext context,
        CancellationToken cancellationToken = default) =>
        Task.FromResult(HealthCheckResult.Healthy("EcoCast API is operational."));
}
