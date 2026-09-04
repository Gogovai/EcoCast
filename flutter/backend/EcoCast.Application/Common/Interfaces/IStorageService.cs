namespace EcoCast.Application.Common.Interfaces;

public interface IStorageService
{
    Task<StorageFileResult> UploadPodcastCoverAsync(
        Guid userId,
        Guid podcastId,
        Stream content,
        string contentType,
        string extension,
        CancellationToken cancellationToken = default);

    Task<StorageFileResult> UploadPodcastBannerAsync(
        Guid userId,
        Guid podcastId,
        Stream content,
        string contentType,
        string extension,
        CancellationToken cancellationToken = default);

    Task<StorageFileResult> UploadEpisodeThumbnailAsync(
        Guid userId,
        Guid episodeId,
        Stream content,
        string contentType,
        string extension,
        CancellationToken cancellationToken = default);

    Task<StorageFileResult> UploadEpisodeAudioAsync(
        Guid userId,
        Guid episodeId,
        Stream content,
        string contentType,
        string extension,
        CancellationToken cancellationToken = default);

    Task DeleteFileAsync(
        Guid userId,
        string bucket,
        string path,
        CancellationToken cancellationToken = default);

    Task<string> GenerateSignedUrlAsync(
        Guid userId,
        string bucket,
        string path,
        int expiresInSeconds = 3_600,
        CancellationToken cancellationToken = default);
}

public sealed record StorageFileResult(string Bucket, string Path, string Url);
