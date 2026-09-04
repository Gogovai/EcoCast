using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using EcoCast.Application.Common.Interfaces;
using EcoCast.Domain.Interfaces;
using EcoCast.Infrastructure.Data;
using EcoCast.Infrastructure.Repositories;
using EcoCast.Infrastructure.Security;
using EcoCast.Infrastructure.Services;
using EcoCast.Infrastructure.Storage;

namespace EcoCast.Infrastructure;

public static class DependencyInjection
{
    public static IServiceCollection AddInfrastructure(this IServiceCollection services, IConfiguration configuration)
    {
        var connectionString = configuration.GetConnectionString("Postgres")
            ?? throw new InvalidOperationException("The Postgres connection string is not configured.");

        services.AddDbContext<EcoCastDbContext>(options =>
            options.UseNpgsql(connectionString, npgsql => npgsql.MigrationsAssembly(typeof(AssemblyMarker).Assembly.FullName)));
        services.AddScoped(typeof(IRepository<>), typeof(Repository<>));
        services.AddScoped<IPodcastRepository, PodcastRepository>();
        services.AddScoped<IEpisodeRepository, EpisodeRepository>();
        services.AddScoped<IPodcastLikeRepository, PodcastLikeRepository>();
        services.AddScoped<IPodcastCommentRepository, PodcastCommentRepository>();
        services.AddScoped<IPodcastFollowRepository, PodcastFollowRepository>();
        services.AddScoped<ILiveRoomRepository, LiveRoomRepository>();
        services.AddScoped<ILiveRoomRealtimeRepository, LiveRoomRealtimeRepository>();
        services.AddScoped<ICreatorEconomyRepository, CreatorEconomyRepository>();
        services.AddScoped<IPodcastSocialService, PodcastSocialService>();
        services.AddScoped<IIdentityStore, IdentityStore>();
        services.AddSingleton<IPasswordHasher, PasswordHasher>();
        services.AddScoped<IJwtTokenService, JwtTokenService>();
        services.Configure<JwtOptions>(configuration.GetSection(JwtOptions.SectionName));
        services.Configure<SocialAuthOptions>(configuration.GetSection(SocialAuthOptions.SectionName));
        services.AddHttpClient<ISocialLoginService, SocialLoginService>(client =>
        {
            client.Timeout = TimeSpan.FromSeconds(15);
        });
        services.AddOptions<SupabaseStorageOptions>()
            .Configure(options =>
            {
                options.Url = configuration["Supabase:Url"] ?? configuration["SUPABASE_URL"] ?? string.Empty;
                options.AnonKey = configuration["Supabase:AnonKey"] ?? configuration["SUPABASE_ANON_KEY"] ?? string.Empty;
                options.ServiceKey = configuration["Supabase:ServiceKey"] ?? configuration["SUPABASE_SERVICE_KEY"] ?? string.Empty;
            });
        services.AddHttpClient<IStorageService, SupabaseStorageService>(client =>
        {
            client.Timeout = TimeSpan.FromMinutes(15);
        });

        services.AddHttpClient<ISupabaseNotifier, SupabaseNotifier>((sp, client) =>
        {
            var opts = sp.GetRequiredService<Microsoft.Extensions.Options.IOptions<SupabaseStorageOptions>>().Value;
            if (!string.IsNullOrWhiteSpace(opts.Url)) client.BaseAddress = new Uri(opts.Url);
            if (!string.IsNullOrWhiteSpace(opts.ServiceKey))
            {
                client.DefaultRequestHeaders.Add("apikey", opts.ServiceKey);
                client.DefaultRequestHeaders.Authorization = new System.Net.Http.Headers.AuthenticationHeaderValue("Bearer", opts.ServiceKey);
            }
        });

        return services;
    }
}
