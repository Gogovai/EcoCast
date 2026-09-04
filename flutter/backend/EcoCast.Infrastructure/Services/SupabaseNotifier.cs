using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using Microsoft.Extensions.Options;
using EcoCast.Domain.Entities;
using EcoCast.Domain.Interfaces;
using EcoCast.Infrastructure.Storage;

namespace EcoCast.Infrastructure.Services;

public sealed class SupabaseNotifier : ISupabaseNotifier
{
    private readonly HttpClient httpClient;
    private readonly SupabaseStorageOptions options;

    public SupabaseNotifier(HttpClient httpClient, IOptions<SupabaseStorageOptions> options)
    {
        this.httpClient = httpClient;
        this.options = options.Value;
        if (!string.IsNullOrWhiteSpace(this.options.Url))
        {
            httpClient.BaseAddress = new Uri(this.options.Url);
        }
        if (!string.IsNullOrWhiteSpace(this.options.ServiceKey))
        {
            httpClient.DefaultRequestHeaders.Add("apikey", this.options.ServiceKey);
            httpClient.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", this.options.ServiceKey);
        }
    }

    public async Task NotifyGiftAsync(GiftTransaction transaction, CancellationToken cancellationToken = default)
    {
        if (string.IsNullOrWhiteSpace(options.Url) || string.IsNullOrWhiteSpace(options.ServiceKey))
            return;

        var payload = new Dictionary<string, object?>
        {
            ["id"] = transaction.Id,
            ["from_user_id"] = transaction.FromUserId,
            ["creator_id"] = transaction.CreatorId,
            ["gift_id"] = transaction.GiftId,
            ["room_id"] = transaction.RoomId,
            ["coin_cost"] = transaction.CoinCost,
            ["creator_share"] = transaction.CreatorShare,
            ["platform_share"] = transaction.PlatformShare,
            ["created_at"] = transaction.CreatedAt
        };

        var json = JsonSerializer.Serialize(payload);
        using var content = new StringContent(json, Encoding.UTF8, "application/json");
        // Post to PostgREST insert endpoint for gift_transactions
        var resp = await httpClient.PostAsync($"/rest/v1/gift_transactions", content, cancellationToken);
        resp.EnsureSuccessStatusCode();
    }
}
