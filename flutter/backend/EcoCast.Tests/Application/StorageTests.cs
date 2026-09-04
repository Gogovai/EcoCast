using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Security.Claims;
using System.Text;
using System.Text.Json;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Options;
using EcoCast.API.Controllers;
using EcoCast.Application.Common.Interfaces;
using EcoCast.Domain.Entities;
using EcoCast.Domain.Interfaces;
using EcoCast.Infrastructure.Storage;
using Xunit;

namespace EcoCast.Tests.Application;

public sealed class StorageTests
{
    [Fact]
    public async Task Upload_podcast_cover_returns_unique_public_url()
    {
        var userId = Guid.NewGuid();
        var podcast = new Podcast(userId, "Podcast", null, "Technology", "en", null, null, null, true);
        var handler = new RecordingHandler();
        var service = CreateService(handler, new FakePodcastRepository(podcast));

        var result = await service.UploadPodcastCoverAsync(userId, podcast.Id, new MemoryStream([1, 2, 3]), "image/png", ".png");

        Assert.Equal("podcast-covers", result.Bucket);
        Assert.StartsWith($"{userId:D}/{podcast.Id:D}/", result.Path);
        Assert.EndsWith(".png", result.Path);
        Assert.Contains("/storage/v1/object/public/podcast-covers/", result.Url);
        Assert.Equal(HttpMethod.Post, handler.LastRequest!.Method);
    }

    [Fact]
    public async Task Upload_rejects_non_owner()
    {
        var podcast = new Podcast(Guid.NewGuid(), "Podcast", null, "Technology", "en", null, null, null, true);
        var service = CreateService(new RecordingHandler(), new FakePodcastRepository(podcast));

        await Assert.ThrowsAsync<UnauthorizedAccessException>(() => service.UploadPodcastCoverAsync(
            Guid.NewGuid(), podcast.Id, new MemoryStream([1]), "image/png", ".png"));
    }

    [Fact]
    public async Task Delete_file_sends_delete_request()
    {
        var userId = Guid.NewGuid();
        var handler = new RecordingHandler();
        var service = CreateService(handler, new FakePodcastRepository());
        var path = $"{userId:D}/{Guid.NewGuid():D}/{Guid.NewGuid():N}.png";

        await service.DeleteFileAsync(userId, "podcast-covers", path);

        Assert.Equal(HttpMethod.Delete, handler.LastRequest!.Method);
        Assert.Contains("podcast-covers", handler.LastRequest.RequestUri!.ToString());
    }

    [Fact]
    public async Task Signed_url_generation_returns_absolute_url()
    {
        var userId = Guid.NewGuid();
        var handler = new RecordingHandler
        {
            ResponseFactory = (_, _) => new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = JsonContent.Create(new { signedURL = "/object/sign/podcast-covers/file.png?token=test" })
            }
        };
        var service = CreateService(handler, new FakePodcastRepository());
        var path = $"{userId:D}/{Guid.NewGuid():D}/file.png";

        var result = await service.GenerateSignedUrlAsync(userId, "podcast-covers", path);

        Assert.StartsWith("https://example.supabase.co/storage/v1/object/sign/", result);
    }

    [Fact]
    public async Task Storage_controller_rejects_invalid_file_type()
    {
        var controller = CreateController(new FakeStorageService());
        var file = new FormFile(new MemoryStream([1]), 0, 1, "file", "payload.exe")
        {
            Headers = new HeaderDictionary(),
            ContentType = "application/octet-stream"
        };

        var result = await controller.UploadPodcastCover(Guid.NewGuid(), file, CancellationToken.None);

        Assert.IsType<BadRequestObjectResult>(result.Result);
    }

    [Fact]
    public async Task Storage_controller_rejects_oversized_image()
    {
        var controller = CreateController(new FakeStorageService());
        var file = new FormFile(new MemoryStream([1]), 0, 10 * 1024 * 1024 + 1, "file", "payload.png")
        {
            Headers = new HeaderDictionary(),
            ContentType = "image/png"
        };

        var result = await controller.UploadPodcastCover(Guid.NewGuid(), file, CancellationToken.None);

        Assert.IsType<BadRequestObjectResult>(result.Result);
    }

    [Fact]
    public async Task Storage_controller_rejects_missing_user_identity()
    {
        var controller = new StorageController(new FakeStorageService());
        var file = new FormFile(new MemoryStream([1]), 0, 1, "file", "payload.png")
        {
            Headers = new HeaderDictionary(),
            ContentType = "image/png"
        };

        var result = await controller.UploadPodcastCover(Guid.NewGuid(), file, CancellationToken.None);

        Assert.IsType<UnauthorizedObjectResult>(result.Result);
    }

    private static SupabaseStorageService CreateService(HttpMessageHandler handler, IPodcastRepository podcastRepository) =>
        new(
            new HttpClient(handler),
            Options.Create(new SupabaseStorageOptions
            {
                Url = "https://example.supabase.co",
                ServiceKey = "service-key"
            }),
            podcastRepository,
            new FakeEpisodeRepository());

    private static StorageController CreateController(IStorageService service)
    {
        var controller = new StorageController(service);
        var httpContext = new DefaultHttpContext
        {
            User = new ClaimsPrincipal(new ClaimsIdentity(
                [new Claim(ClaimTypes.NameIdentifier, Guid.NewGuid().ToString())], "test"))
        };
        controller.ControllerContext = new ControllerContext { HttpContext = httpContext };
        return controller;
    }

    private sealed class RecordingHandler : HttpMessageHandler
    {
        public HttpRequestMessage? LastRequest { get; private set; }
        public Func<HttpRequestMessage, CancellationToken, HttpResponseMessage>? ResponseFactory { get; init; }

        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            LastRequest = request;
            return Task.FromResult(ResponseFactory?.Invoke(request, cancellationToken) ?? new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent("{}", Encoding.UTF8, "application/json")
            });
        }
    }

    private sealed class FakePodcastRepository(params Podcast[] podcasts) : IPodcastRepository
    {
        private readonly List<Podcast> items = podcasts.ToList();
        public Task<Podcast?> GetByIdAsync(Guid id, CancellationToken cancellationToken = default) => Task.FromResult(items.SingleOrDefault(item => item.Id == id));
        public Task<Podcast?> GetPublicByIdAsync(Guid id, CancellationToken cancellationToken = default) => Task.FromResult(items.SingleOrDefault(item => item.Id == id && item.IsPublic));
        public Task<IReadOnlyList<Podcast>> GetByCreatorIdAsync(Guid creatorId, CancellationToken cancellationToken = default) => Task.FromResult<IReadOnlyList<Podcast>>(items.Where(item => item.CreatorId == creatorId).ToList());
        public Task<IReadOnlyList<Podcast>> GetPublicAsync(CancellationToken cancellationToken = default) => Task.FromResult<IReadOnlyList<Podcast>>(items.Where(item => item.IsPublic).ToList());
        public Task AddAsync(Podcast podcast, CancellationToken cancellationToken = default) => Task.CompletedTask;
        public void Update(Podcast podcast) { }
        public void Remove(Podcast podcast) { }
        public Task SaveChangesAsync(CancellationToken cancellationToken = default) => Task.CompletedTask;
    }

    private sealed class FakeEpisodeRepository : IEpisodeRepository
    {
        public Task<Episode?> GetByIdAsync(Guid id, CancellationToken cancellationToken = default) => Task.FromResult<Episode?>(null);
        public Task<Episode?> GetPublicByIdAsync(Guid id, CancellationToken cancellationToken = default) => Task.FromResult<Episode?>(null);
        public Task<IReadOnlyList<Episode>> GetByPodcastIdAsync(Guid podcastId, CancellationToken cancellationToken = default) => Task.FromResult<IReadOnlyList<Episode>>([]);
        public Task<IReadOnlyList<Episode>> GetByCreatorIdAsync(Guid creatorId, CancellationToken cancellationToken = default) => Task.FromResult<IReadOnlyList<Episode>>([]);
        public Task AddAsync(Episode episode, CancellationToken cancellationToken = default) => Task.CompletedTask;
        public void Update(Episode episode) { }
        public void Remove(Episode episode) { }
        public Task SaveChangesAsync(CancellationToken cancellationToken = default) => Task.CompletedTask;
    }

    private sealed class FakeStorageService : IStorageService
    {
        public Task<StorageFileResult> UploadPodcastCoverAsync(Guid userId, Guid podcastId, Stream content, string contentType, string extension, CancellationToken cancellationToken = default) => Task.FromResult(new StorageFileResult("bucket", "path", "url"));
        public Task<StorageFileResult> UploadPodcastBannerAsync(Guid userId, Guid podcastId, Stream content, string contentType, string extension, CancellationToken cancellationToken = default) => Task.FromResult(new StorageFileResult("bucket", "path", "url"));
        public Task<StorageFileResult> UploadEpisodeThumbnailAsync(Guid userId, Guid episodeId, Stream content, string contentType, string extension, CancellationToken cancellationToken = default) => Task.FromResult(new StorageFileResult("bucket", "path", "url"));
        public Task<StorageFileResult> UploadEpisodeAudioAsync(Guid userId, Guid episodeId, Stream content, string contentType, string extension, CancellationToken cancellationToken = default) => Task.FromResult(new StorageFileResult("bucket", "path", "url"));
        public Task DeleteFileAsync(Guid userId, string bucket, string path, CancellationToken cancellationToken = default) => Task.CompletedTask;
        public Task<string> GenerateSignedUrlAsync(Guid userId, string bucket, string path, int expiresInSeconds = 3_600, CancellationToken cancellationToken = default) => Task.FromResult("url");
    }
}
