using AutoMapper;
using Microsoft.Extensions.Logging.Abstractions;
using EcoCast.Application.Common.Mappings;
using EcoCast.Application.Features.Episodes.Commands;
using EcoCast.Application.Features.Episodes.DTOs;
using EcoCast.Application.Features.Episodes.Handlers;
using EcoCast.Application.Features.Episodes.Validators;
using EcoCast.Domain.Entities;
using EcoCast.Domain.Interfaces;
using EcoCast.Shared.Exceptions;
using Xunit;

namespace EcoCast.Tests.Application;

public sealed class EpisodeTests
{
    private static IMapper CreateMapper() =>
        new MapperConfiguration(
            configuration => configuration.AddProfile<MappingProfile>(),
            NullLoggerFactory.Instance).CreateMapper();

    [Fact]
    public async Task Create_episode_success_for_podcast_owner()
    {
        var creatorId = Guid.NewGuid();
        var podcast = new Podcast(creatorId, "Podcast", null, "Technology", "en", null, null, null, true);
        var repository = new FakeEpisodeRepository();
        var podcastRepository = new FakePodcastRepository(podcast);
        var handler = new CreateEpisodeCommandHandler(repository, podcastRepository, CreateMapper());

        var result = await handler.Handle(new CreateEpisodeCommand(creatorId, CreateRequest(podcast.Id)), CancellationToken.None);

        Assert.Equal(podcast.Id, result.PodcastId);
        Assert.Equal("Episode title", result.Title);
        Assert.Single(repository.Episodes);
    }

    [Fact]
    public async Task Create_episode_rejects_missing_podcast()
    {
        var handler = new CreateEpisodeCommandHandler(new FakeEpisodeRepository(), new FakePodcastRepository(), CreateMapper());

        await Assert.ThrowsAsync<EcoCast.Shared.Exceptions.ApplicationException>(() => handler.Handle(
            new CreateEpisodeCommand(Guid.NewGuid(), CreateRequest(Guid.NewGuid())), CancellationToken.None));
    }

    [Fact]
    public async Task Update_episode_success_for_podcast_owner()
    {
        var creatorId = Guid.NewGuid();
        var podcast = new Podcast(creatorId, "Podcast", null, "Technology", "en", null, null, null, true);
        var episode = CreateEpisode(podcast);
        var repository = new FakeEpisodeRepository(episode);
        var handler = new UpdateEpisodeCommandHandler(repository, CreateMapper());

        var result = await handler.Handle(new UpdateEpisodeCommand(
            creatorId,
            episode.Id,
            new UpdateEpisodeRequest("Updated title", "Updated description", 2, 1, TimeSpan.FromMinutes(30), "audio-2", null, "Draft")), CancellationToken.None);

        Assert.Equal("Updated title", result.Title);
        Assert.Equal(2, result.EpisodeNumber);
    }

    [Fact]
    public async Task Delete_episode_success_for_podcast_owner()
    {
        var creatorId = Guid.NewGuid();
        var podcast = new Podcast(creatorId, "Podcast", null, "Technology", "en", null, null, null, true);
        var episode = CreateEpisode(podcast);
        var repository = new FakeEpisodeRepository(episode);
        var handler = new DeleteEpisodeCommandHandler(repository);

        await handler.Handle(new DeleteEpisodeCommand(creatorId, episode.Id), CancellationToken.None);

        Assert.Empty(repository.Episodes);
    }

    [Fact]
    public async Task Publish_episode_sets_published_state()
    {
        var creatorId = Guid.NewGuid();
        var podcast = new Podcast(creatorId, "Podcast", null, "Technology", "en", null, null, null, true);
        var episode = CreateEpisode(podcast);
        var repository = new FakeEpisodeRepository(episode);
        var handler = new PublishEpisodeCommandHandler(repository, CreateMapper());

        var result = await handler.Handle(new PublishEpisodeCommand(creatorId, episode.Id), CancellationToken.None);

        Assert.True(result.IsPublished);
        Assert.Equal("Published", result.Status);
        Assert.NotNull(result.PublishedAt);
    }

    [Fact]
    public async Task Episode_mutations_reject_non_owner()
    {
        var creatorId = Guid.NewGuid();
        var podcast = new Podcast(creatorId, "Podcast", null, "Technology", "en", null, null, null, true);
        var episode = CreateEpisode(podcast);
        var repository = new FakeEpisodeRepository(episode);
        var request = new UpdateEpisodeRequest("Updated", null, 1, 1, TimeSpan.FromMinutes(10), "audio", null, "Draft");

        await Assert.ThrowsAsync<UnauthorizedAccessException>(() => new UpdateEpisodeCommandHandler(repository, CreateMapper())
            .Handle(new UpdateEpisodeCommand(Guid.NewGuid(), episode.Id, request), CancellationToken.None));
        await Assert.ThrowsAsync<UnauthorizedAccessException>(() => new DeleteEpisodeCommandHandler(repository)
            .Handle(new DeleteEpisodeCommand(Guid.NewGuid(), episode.Id), CancellationToken.None));
        await Assert.ThrowsAsync<UnauthorizedAccessException>(() => new PublishEpisodeCommandHandler(repository, CreateMapper())
            .Handle(new PublishEpisodeCommand(Guid.NewGuid(), episode.Id), CancellationToken.None));
    }

    [Fact]
    public async Task Episode_validator_rejects_invalid_fields()
    {
        var validator = new CreateEpisodeValidator();
        var result = await validator.ValidateAsync(new CreateEpisodeCommand(
            Guid.NewGuid(),
            new CreateEpisodeRequest(Guid.Empty, string.Empty, new string('x', 3_001), 0, 0, TimeSpan.Zero, string.Empty, null, string.Empty)));

        Assert.False(result.IsValid);
        Assert.Contains(result.Errors, error => error.PropertyName.Contains("PodcastId"));
        Assert.Contains(result.Errors, error => error.PropertyName.Contains("Title"));
        Assert.Contains(result.Errors, error => error.PropertyName.Contains("Description"));
        Assert.Contains(result.Errors, error => error.PropertyName.Contains("EpisodeNumber"));
    }

    private static CreateEpisodeRequest CreateRequest(Guid podcastId) =>
        new(podcastId, "Episode title", "Description", 1, 1, TimeSpan.FromMinutes(20), "audio-url", null, "Draft");

    private static Episode CreateEpisode(Podcast podcast)
    {
        var episode = new Episode(podcast.Id, "Episode title", "Description", 1, 1, TimeSpan.FromMinutes(20), "audio-url", null, "Draft", false);
        typeof(Episode).GetProperty(nameof(Episode.Podcast))!.SetValue(episode, podcast);
        return episode;
    }

    private sealed class FakeEpisodeRepository(params Episode[] episodes) : IEpisodeRepository
    {
        public List<Episode> Episodes { get; } = episodes.ToList();

        public Task<Episode?> GetByIdAsync(Guid id, CancellationToken cancellationToken = default) =>
            Task.FromResult(Episodes.SingleOrDefault(episode => episode.Id == id));

        public Task<Episode?> GetPublicByIdAsync(Guid id, CancellationToken cancellationToken = default) =>
            Task.FromResult(Episodes.SingleOrDefault(episode => episode.Id == id && episode.IsPublished));

        public Task<IReadOnlyList<Episode>> GetByPodcastIdAsync(Guid podcastId, CancellationToken cancellationToken = default) =>
            Task.FromResult<IReadOnlyList<Episode>>(Episodes.Where(episode => episode.PodcastId == podcastId).ToList());

        public Task<IReadOnlyList<Episode>> GetByCreatorIdAsync(Guid creatorId, CancellationToken cancellationToken = default) =>
            Task.FromResult<IReadOnlyList<Episode>>(Episodes.Where(episode => episode.Podcast.CreatorId == creatorId).ToList());

        public Task AddAsync(Episode episode, CancellationToken cancellationToken = default)
        {
            Episodes.Add(episode);
            return Task.CompletedTask;
        }

        public void Update(Episode episode)
        {
        }

        public void Remove(Episode episode) => Episodes.Remove(episode);

        public Task SaveChangesAsync(CancellationToken cancellationToken = default) => Task.CompletedTask;
    }

    private sealed class FakePodcastRepository(params Podcast[] podcasts) : IPodcastRepository
    {
        private readonly List<Podcast> podcasts = podcasts.ToList();

        public Task<Podcast?> GetByIdAsync(Guid id, CancellationToken cancellationToken = default) =>
            Task.FromResult(podcasts.SingleOrDefault(podcast => podcast.Id == id));

        public Task<Podcast?> GetPublicByIdAsync(Guid id, CancellationToken cancellationToken = default) =>
            Task.FromResult(podcasts.SingleOrDefault(podcast => podcast.Id == id && podcast.IsPublic));

        public Task<IReadOnlyList<Podcast>> GetByCreatorIdAsync(Guid creatorId, CancellationToken cancellationToken = default) =>
            Task.FromResult<IReadOnlyList<Podcast>>(podcasts.Where(podcast => podcast.CreatorId == creatorId).ToList());

        public Task<IReadOnlyList<Podcast>> GetPublicAsync(CancellationToken cancellationToken = default) =>
            Task.FromResult<IReadOnlyList<Podcast>>(podcasts.Where(podcast => podcast.IsPublic).ToList());

        public Task AddAsync(Podcast podcast, CancellationToken cancellationToken = default) => Task.CompletedTask;
        public void Update(Podcast podcast) { }
        public void Remove(Podcast podcast) { }
        public Task SaveChangesAsync(CancellationToken cancellationToken = default) => Task.CompletedTask;
    }
}
