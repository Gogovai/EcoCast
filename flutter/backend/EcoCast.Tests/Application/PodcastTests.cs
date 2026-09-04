using AutoMapper;
using Microsoft.Extensions.Logging.Abstractions;
using EcoCast.Application.Common.Mappings;
using EcoCast.Application.Features.Podcasts.Commands;
using EcoCast.Application.Features.Podcasts.DTOs;
using EcoCast.Application.Features.Podcasts.Handlers;
using EcoCast.Application.Features.Podcasts.Validators;
using EcoCast.Domain.Entities;
using EcoCast.Domain.Interfaces;
using Xunit;

namespace EcoCast.Tests.Application;

public sealed class PodcastTests
{
    private static IMapper CreateMapper() =>
        new MapperConfiguration(
            configuration => configuration.AddProfile<MappingProfile>(),
            NullLoggerFactory.Instance).CreateMapper();

    [Fact]
    public async Task Create_podcast_success()
    {
        var repository = new FakePodcastRepository();
        var creatorId = Guid.NewGuid();
        var handler = new CreatePodcastCommandHandler(repository, CreateMapper());

        var result = await handler.Handle(
            new CreatePodcastCommand(
                creatorId,
                new CreatePodcastRequest("  EcoCast  ", "Description", "Technology", "en", "US", null, null, true)),
            CancellationToken.None);

        Assert.NotEqual(Guid.Empty, result.Id);
        Assert.Equal(creatorId, result.CreatorId);
        Assert.Equal("EcoCast", result.Title);
        Assert.Single(repository.Podcasts);
    }

    [Fact]
    public async Task Update_podcast_success_for_creator()
    {
        var creatorId = Guid.NewGuid();
        var podcast = new Podcast(creatorId, "Old title", null, "Technology", "en", null, null, null, true);
        var repository = new FakePodcastRepository(podcast);
        var handler = new UpdatePodcastCommandHandler(repository, CreateMapper());

        var result = await handler.Handle(
            new UpdatePodcastCommand(
                creatorId,
                podcast.Id,
                new UpdatePodcastRequest("New title", "Updated", "News", "fr", "CA", null, null, false)),
            CancellationToken.None);

        Assert.Equal("New title", result.Title);
        Assert.False(result.IsPublic);
        Assert.Equal("New title", repository.Podcasts[0].Title);
    }

    [Fact]
    public async Task Delete_podcast_success_for_creator()
    {
        var creatorId = Guid.NewGuid();
        var podcast = new Podcast(creatorId, "Title", null, "Technology", "en", null, null, null, true);
        var repository = new FakePodcastRepository(podcast);
        var handler = new DeletePodcastCommandHandler(repository);

        await handler.Handle(new DeletePodcastCommand(creatorId, podcast.Id), CancellationToken.None);

        Assert.Empty(repository.Podcasts);
    }

    [Fact]
    public async Task Podcast_validator_rejects_invalid_required_fields_and_lengths()
    {
        var validator = new CreatePodcastValidator();
        var result = await validator.ValidateAsync(new CreatePodcastCommand(
            Guid.NewGuid(),
            new CreatePodcastRequest(string.Empty, new string('x', 2_001), string.Empty, string.Empty, null, null, null, true)));

        Assert.False(result.IsValid);
        Assert.Contains(result.Errors, error => error.PropertyName.Contains("Title"));
        Assert.Contains(result.Errors, error => error.PropertyName.Contains("Description"));
        Assert.Contains(result.Errors, error => error.PropertyName.Contains("Category"));
        Assert.Contains(result.Errors, error => error.PropertyName.Contains("Language"));
    }

    [Fact]
    public async Task Update_podcast_rejects_non_creator()
    {
        var creatorId = Guid.NewGuid();
        var podcast = new Podcast(creatorId, "Title", null, "Technology", "en", null, null, null, true);
        var repository = new FakePodcastRepository(podcast);
        var handler = new UpdatePodcastCommandHandler(repository, CreateMapper());

        await Assert.ThrowsAsync<UnauthorizedAccessException>(() => handler.Handle(
            new UpdatePodcastCommand(
                Guid.NewGuid(),
                podcast.Id,
                new UpdatePodcastRequest("New title", null, "Technology", "en", null, null, null, true)),
            CancellationToken.None));
    }

    private sealed class FakePodcastRepository(params Podcast[] podcasts) : IPodcastRepository
    {
        public List<Podcast> Podcasts { get; } = podcasts.ToList();

        public Task<Podcast?> GetByIdAsync(Guid id, CancellationToken cancellationToken = default) =>
            Task.FromResult(Podcasts.SingleOrDefault(podcast => podcast.Id == id));

        public Task<Podcast?> GetPublicByIdAsync(Guid id, CancellationToken cancellationToken = default) =>
            Task.FromResult(Podcasts.SingleOrDefault(podcast => podcast.Id == id && podcast.IsPublic));

        public Task<IReadOnlyList<Podcast>> GetByCreatorIdAsync(Guid creatorId, CancellationToken cancellationToken = default) =>
            Task.FromResult<IReadOnlyList<Podcast>>(Podcasts.Where(podcast => podcast.CreatorId == creatorId).ToList());

        public Task<IReadOnlyList<Podcast>> GetPublicAsync(CancellationToken cancellationToken = default) =>
            Task.FromResult<IReadOnlyList<Podcast>>(Podcasts.Where(podcast => podcast.IsPublic).ToList());

        public Task AddAsync(Podcast podcast, CancellationToken cancellationToken = default)
        {
            Podcasts.Add(podcast);
            return Task.CompletedTask;
        }

        public void Update(Podcast podcast)
        {
        }

        public void Remove(Podcast podcast) => Podcasts.Remove(podcast);

        public Task SaveChangesAsync(CancellationToken cancellationToken = default) => Task.CompletedTask;
    }
}
