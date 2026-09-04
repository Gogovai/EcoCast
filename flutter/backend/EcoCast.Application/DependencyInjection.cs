using FluentValidation;
using MediatR;
using Microsoft.Extensions.DependencyInjection;
using EcoCast.Application.Common.Behaviors;
using EcoCast.Application.Common.Mappings;

namespace EcoCast.Application;

public static class DependencyInjection
{
    public static IServiceCollection AddApplication(this IServiceCollection services)
    {
        var assembly = typeof(AssemblyMarker).Assembly;
        services.AddMediatR(configuration =>
        {
            configuration.RegisterServicesFromAssembly(assembly);
            configuration.AddOpenBehavior(typeof(ExceptionHandlingBehavior<,>));
            configuration.AddOpenBehavior(typeof(LoggingBehavior<,>));
            configuration.AddOpenBehavior(typeof(ValidationBehavior<,>));
        });
        services.AddValidatorsFromAssembly(assembly);
        services.AddAutoMapper(configuration => configuration.AddMaps(typeof(MappingProfile).Assembly));
        return services;
    }
}
