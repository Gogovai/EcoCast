using System.Net.Http.Json;
using System.Text.Json.Serialization;
using Microsoft.Extensions.Options;
using EcoCast.Application.Common.Interfaces;
using EcoCast.Domain.Entities;
using EcoCast.Domain.Interfaces;
using EcoCast.Shared.Exceptions;

namespace EcoCast.Infrastructure.Storage;

public sealed class SupabaseStorageService(
    HttpClient httpClient,
    IOptions<SupabaseStorageOptions> options,
    IPodcastRepository podcastRepository,
    IEpisodeRepository episodeRepository) : IStorageService
{
    private static readonly HashSet<string> AllowedBuckets =
    [
        "podcast-covers",
        "podcast-banners",
        "episode-thumbnails",
        "episode-audio"
    ];

    private readonly SupabaseStorageOptions storageOptions = options.Value;

    public Task<StorageFileResult> UploadPodcastCoverAsync(
        Guid userId,
        Guid podcastId,
        Stream content,
        string contentType,
        string extension,
        CancellationToken cancellationToken = default) =>
        UploadPodcastFileAsync(userId, podcastId, "podcast-covers", content, contentType, extension, cancellationToken);

    public Task<StorageFileResult> UploadPodcastBannerAsync(
        Guid userId,
        Guid podcastId,
        Stream content,
        string contentType,
        string extension,
        CancellationToken cancellationToken = default) =>
        UploadPodcastFileAsync(userId, podcastId, "podcast-banners", content, contentType, extension, cancellationToken);

    public Task<StorageFileResult> UploadEpisodeThumbnailAsync(
        Guid userId,
        Guid episodeId,
        Stream content,
        string contentType,
        string extension,
        CancellationToken cancellationToken = default) =>
        UploadEpisodeFileAsync(userId, episodeId, "episode-thumbnails", content, contentType, extension, cancellationToken);

    public Task<StorageFileResult> UploadEpisodeAudioAsync(
        Guid userId,
        Guid episodeId,
        Stream content,
        string contentType,
        string extension,
        CancellationToken cancellationToken = default) =>
        UploadEpisodeFileAsync(userId, episodeId, "episode-audio", content, contentType, extension, cancellationToken);

    public async Task DeleteFileAsync(
        Guid userId,
        string bucket,
        string path,
        CancellationToken cancellationToken = default)
    {
        ValidateBucketAndOwnedPath(userId, bucket, path);
        EnsureConfigured();
        using var request = new HttpRequestMessage(HttpMethod.Delete, BuildUri($"storage/v1/object/{Uri.EscapeDataString(bucket)}"))
        {
            Content = JsonContent.Create(new[] { new StorageObjectRequest(path) })
        };
        AddServiceHeaders(request);
        await EnsureSuccessAsync(await httpClient.SendAsync(request, cancellationToken), "delete the storage file", cancellationToken);
    }

    public async Task<string> GenerateSignedUrlAsync(
        Guid userId,
        string bucket,
        string path,
        int expiresInSeconds = 3_600,
        CancellationToken cancellationToken = default)
    {
        ValidateBucketAndOwnedPath(userId, bucket, path);
        if (expiresInSeconds is < 1 or > 86_400)
        {
            throw new EcoCast.Shared.Exceptions.ApplicationException("Signed URL expiration must be between 1 and 86400 seconds.");
        }

        EnsureConfigured();
        using var request = new HttpRequestMessage(HttpMethod.Post, BuildUri($"storage/v1/object/sign/{Uri.EscapeDataString(bucket)}"))
        {
            Content = JsonContent.Create(new SignedUrlRequest(path, expiresInSeconds))
        };
        AddServiceHeaders(request);
        var response = await SendAndReadAsync<SignedUrlResponse>(request, "generate a signed URL", cancellationToken);
        var signedPath = response.SignedUrl;
        return signedPath.StartsWith("http", StringComparison.OrdinalIgnoreCase)
            ? signedPath
            : $"{storageOptions.Url.TrimEnd('/')}/storage/v1{(signedPath.StartsWith('/') ? signedPath : $"/{signedPath}")}";
    }

    private async Task<StorageFileResult> UploadPodcastFileAsync(
        Guid userId,
        Guid podcastId,
        string bucket,
        Stream content,
        string contentType,
        string extension,
        CancellationToken cancellationToken)
    {
        var podcast = await podcastRepository.GetByIdAsync(podcastId, cancellationToken)
            ?? throw new EcoCast.Shared.Exceptions.ApplicationException("The specified podcast does not exist.");
        EnsureOwner(podcast, userId);
        return await UploadAsync(userId, podcastId, bucket, content, contentType, extension, cancellationToken);
    }

    private async Task<StorageFileResult> UploadEpisodeFileAsync(
        Guid userId,
        Guid episodeId,
        string bucket,
        Stream content,
        string contentType,
        string extension,
        CancellationToken cancellationToken)
    {
        var episode = await episodeRepository.GetByIdAsync(episodeId, cancellationToken)
            ?? throw new EcoCast.Shared.Exceptions.ApplicationException("The specified episode does not exist.");
        if (episode.Podcast?.CreatorId != userId)
        {
            throw new UnauthorizedAccessException("Only the podcast owner may upload episode media.");
        }

        return await UploadAsync(userId, episodeId, bucket, content, contentType, extension, cancellationToken);
    }

    private async Task<StorageFileResult> UploadAsync(
        Guid userId,
        Guid resourceId,
        string bucket,
        Stream content,
        string contentType,
        string extension,
        CancellationToken cancellationToken)
    {
        EnsureConfigured();
        var normalizedExtension = NormalizeExtension(extension);
        var path = $"{userId:D}/{resourceId:D}/{Guid.NewGuid():N}{normalizedExtension}";
        using var request = new HttpRequestMessage(HttpMethod.Post, BuildUri($"storage/v1/object/{Uri.EscapeDataString(bucket)}/{Uri.EscapeDataString(path)}"))
        {
            Content = new StreamContent(content)
        };
        request.Content.Headers.ContentType = new System.Net.Http.Headers.MediaTypeHeaderValue(contentType);
        AddServiceHeaders(request);
        await EnsureSuccessAsync(await httpClient.SendAsync(request, cancellationToken), "upload the storage file", cancellationToken);
        return new StorageFileResult(bucket, path, $"{storageOptions.Url.TrimEnd('/')}/storage/v1/object/public/{bucket}/{path}");
    }

    private void AddServiceHeaders(HttpRequestMessage request)
    {
        request.Headers.TryAddWithoutValidation("apikey", storageOptions.ServiceKey);
        request.Headers.Authorization = new System.Net.Http.Headers.AuthenticationHeaderValue("Bearer", storageOptions.ServiceKey);
    }

    private void EnsureConfigured()
    {
        if (!Uri.TryCreate(storageOptions.Url, UriKind.Absolute, out _)
            || string.IsNullOrWhiteSpace(storageOptions.ServiceKey))
        {
            throw new InvalidOperationException("Supabase Storage is not configured.");
        }
    }

    private Uri BuildUri(string relativePath) =>
        new($"{storageOptions.Url.TrimEnd('/')}/{relativePath}");

    private static void EnsureOwner(Podcast podcast, Guid userId)
    {
        if (podcast.CreatorId != userId)
        {
            throw new UnauthorizedAccessException("Only the podcast owner may upload podcast media.");
        }
    }

    private static void ValidateBucketAndOwnedPath(Guid userId, string bucket, string path)
    {
        if (!AllowedBuckets.Contains(bucket) || string.IsNullOrWhiteSpace(path) || path.Contains("..", StringComparison.Ordinal))
        {
            throw new EcoCast.Shared.Exceptions.ApplicationException("The storage bucket or file path is invalid.");
        }

        var ownerPrefix = $"{userId:D}/";
        if (!path.StartsWith(ownerPrefix, StringComparison.OrdinalIgnoreCase))
        {
            throw new UnauthorizedAccessException("You are not authorized to access this storage file.");
        }
    }

    private static string NormalizeExtension(string extension)
    {
        var normalized = extension.Trim().ToLowerInvariant();
        return normalized.StartsWith('.') ? normalized : $".{normalized}";
    }

    private async Task<T> SendAndReadAsync<T>(HttpRequestMessage request, string operation, CancellationToken cancellationToken)
    {
        var response = await httpClient.SendAsync(request, cancellationToken);
        await EnsureSuccessAsync(response, operation, cancellationToken);
        return await response.Content.ReadFromJsonAsync<T>(cancellationToken)
            ?? throw new InvalidOperationException($"Supabase returned an empty response while attempting to {operation}.");
    }

    private static async Task EnsureSuccessAsync(HttpResponseMessage response, string operation, CancellationToken cancellationToken)
    {
        if (response.IsSuccessStatusCode) return;
        var detail = await response.Content.ReadAsStringAsync(cancellationToken);
        throw new InvalidOperationException($"Unable to {operation} in Supabase Storage. Status: {(int)response.StatusCode}. {detail}");
    }

    private sealed record StorageObjectRequest([property: JsonPropertyName("name")] string Name);
    private sealed record SignedUrlRequest(
        [property: JsonPropertyName("path")] string Path,
        [property: JsonPropertyName("expiresIn")] int ExpiresIn);
    private sealed record SignedUrlResponse([property: JsonPropertyName("signedURL")] string SignedUrl);
}
