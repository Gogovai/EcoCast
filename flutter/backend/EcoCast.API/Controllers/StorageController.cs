using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using EcoCast.Application.Common.Interfaces;
using EcoCast.Shared.Responses;

namespace EcoCast.API.Controllers;

[ApiController]
[Authorize]
[Route("api/v1/storage")]
public sealed class StorageController(IStorageService storageService) : ControllerBase
{
    private static readonly HashSet<string> ImageExtensions = [".jpg", ".jpeg", ".png", ".webp"];
    private static readonly HashSet<string> AudioExtensions = [".mp3", ".wav", ".aac", ".m4a"];
    private const long MaximumImageSize = 10 * 1024 * 1024;
    private const long MaximumAudioSize = 500 * 1024 * 1024;

    [HttpPost("podcast-cover")]
    public async Task<ActionResult<ApiResponse<StorageFileResult>>> UploadPodcastCover(
        [FromForm] Guid podcastId,
        [FromForm] IFormFile file,
        CancellationToken cancellationToken)
    {
        if (!TryGetUserId(out var userId)) return UnauthorizedResponse();
        var validation = ValidateFile(file, MaximumImageSize, ImageExtensions);
        if (validation is not null) return BadRequest(ApiErrorResponse.Create(validation, []));
        await using var stream = file.OpenReadStream();
        var result = await storageService.UploadPodcastCoverAsync(userId, podcastId, stream, file.ContentType, GetExtension(file), cancellationToken);
        return Ok(ApiResponse<StorageFileResult>.Ok(result, "Podcast cover uploaded successfully."));
    }

    [HttpPost("podcast-banner")]
    public async Task<ActionResult<ApiResponse<StorageFileResult>>> UploadPodcastBanner(
        [FromForm] Guid podcastId,
        [FromForm] IFormFile file,
        CancellationToken cancellationToken)
    {
        if (!TryGetUserId(out var userId)) return UnauthorizedResponse();
        var validation = ValidateFile(file, MaximumImageSize, ImageExtensions);
        if (validation is not null) return BadRequest(ApiErrorResponse.Create(validation, []));
        await using var stream = file.OpenReadStream();
        var result = await storageService.UploadPodcastBannerAsync(userId, podcastId, stream, file.ContentType, GetExtension(file), cancellationToken);
        return Ok(ApiResponse<StorageFileResult>.Ok(result, "Podcast banner uploaded successfully."));
    }

    [HttpPost("episode-thumbnail")]
    public async Task<ActionResult<ApiResponse<StorageFileResult>>> UploadEpisodeThumbnail(
        [FromForm] Guid episodeId,
        [FromForm] IFormFile file,
        CancellationToken cancellationToken)
    {
        if (!TryGetUserId(out var userId)) return UnauthorizedResponse();
        var validation = ValidateFile(file, MaximumImageSize, ImageExtensions);
        if (validation is not null) return BadRequest(ApiErrorResponse.Create(validation, []));
        await using var stream = file.OpenReadStream();
        var result = await storageService.UploadEpisodeThumbnailAsync(userId, episodeId, stream, file.ContentType, GetExtension(file), cancellationToken);
        return Ok(ApiResponse<StorageFileResult>.Ok(result, "Episode thumbnail uploaded successfully."));
    }

    [HttpPost("episode-audio")]
    public async Task<ActionResult<ApiResponse<StorageFileResult>>> UploadEpisodeAudio(
        [FromForm] Guid episodeId,
        [FromForm] IFormFile file,
        CancellationToken cancellationToken)
    {
        if (!TryGetUserId(out var userId)) return UnauthorizedResponse();
        var validation = ValidateFile(file, MaximumAudioSize, AudioExtensions);
        if (validation is not null) return BadRequest(ApiErrorResponse.Create(validation, []));
        await using var stream = file.OpenReadStream();
        var result = await storageService.UploadEpisodeAudioAsync(userId, episodeId, stream, file.ContentType, GetExtension(file), cancellationToken);
        return Ok(ApiResponse<StorageFileResult>.Ok(result, "Episode audio uploaded successfully."));
    }

    [HttpDelete]
    public async Task<ActionResult<ApiResponse<string>>> Delete(
        [FromBody] StorageFileRequest request,
        CancellationToken cancellationToken)
    {
        if (!TryGetUserId(out var userId)) return UnauthorizedResponse();
        await storageService.DeleteFileAsync(userId, request.Bucket, request.Path, cancellationToken);
        return Ok(ApiResponse<string>.Ok("Storage file deleted successfully.", "Storage file deleted successfully."));
    }

    [HttpGet("signed-url")]
    public async Task<ActionResult<ApiResponse<string>>> GetSignedUrl(
        [FromQuery] string bucket,
        [FromQuery] string path,
        [FromQuery] int expiresInSeconds = 3_600,
        CancellationToken cancellationToken = default)
    {
        if (!TryGetUserId(out var userId)) return UnauthorizedResponse();
        var result = await storageService.GenerateSignedUrlAsync(userId, bucket, path, expiresInSeconds, cancellationToken);
        return Ok(ApiResponse<string>.Ok(result));
    }

    private static string? ValidateFile(IFormFile file, long maximumSize, HashSet<string> allowedExtensions)
    {
        if (file is null || file.Length == 0) return "A file is required.";
        if (file.Length > maximumSize) return $"The file exceeds the maximum size of {maximumSize / (1024 * 1024)} MB.";
        if (!allowedExtensions.Contains(GetExtension(file))) return "The file type is not supported.";
        return null;
    }

    private static string GetExtension(IFormFile file) => Path.GetExtension(file.FileName).ToLowerInvariant();

    private bool TryGetUserId(out Guid userId)
    {
        var subject = User?.FindFirstValue(ClaimTypes.NameIdentifier) ?? User?.FindFirstValue("sub");
        return Guid.TryParse(subject, out userId);
    }

    private UnauthorizedObjectResult UnauthorizedResponse() =>
        Unauthorized(ApiErrorResponse.Create("The access token does not contain a valid user identifier.", []));

    public sealed record StorageFileRequest(string Bucket, string Path);
}
