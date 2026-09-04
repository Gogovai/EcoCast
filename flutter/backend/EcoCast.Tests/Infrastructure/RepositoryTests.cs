using Microsoft.EntityFrameworkCore;
using EcoCast.Domain.Entities;
using EcoCast.Domain.Interfaces;
using EcoCast.Infrastructure.Data;
using EcoCast.Infrastructure.Repositories;
using Xunit;

namespace EcoCast.Tests.Infrastructure;

public sealed class RepositoryTests
{
    [Fact]
    public async Task PodcastRepository_ReturnsPublicPodcastsAndCreatorPodcasts()
    {
        await using var context = CreateContext();
        var creator = new User("creator@example.com", "creator", "hash");
        context.Users.Add(creator);
        context.Podcasts.AddRange(
            new Podcast(creator.Id, "Public show", "desc", "Technology", "en", "US", null, null, true),
            new Podcast(creator.Id, "Private show", "desc", "Technology", "en", "US", null, null, false));
        await context.SaveChangesAsync();

        var repository = new PodcastRepository(context);

        var persistedPublic = await context.Podcasts.SingleAsync(podcast => podcast.Title == "Public show");
        var persistedPrivate = await context.Podcasts.SingleAsync(podcast => podcast.Title == "Private show");
        Assert.True(persistedPublic.IsPublic);
        Assert.False(persistedPrivate.IsPublic);

        var publicPodcasts = await repository.GetPublicAsync();
        var creatorPodcasts = await repository.GetByCreatorIdAsync(creator.Id);

        Assert.Single(publicPodcasts);
        Assert.Equal("Public show", publicPodcasts[0].Title);
        Assert.Equal(2, creatorPodcasts.Count);
    }

    [Fact]
    public async Task EpisodeRepository_ReturnsPublishedEpisodesForPublicPodcast()
    {
        await using var context = CreateContext();
        var creator = new User("creator@example.com", "creator", "hash");
        var podcast = new Podcast(creator.Id, "Public show", "desc", "Technology", "en", "US", null, null, true);
        context.Users.Add(creator);
        context.Podcasts.Add(podcast);
        context.Episodes.AddRange(
            new Episode(podcast.Id, "Episode 1", null, 1, 1, TimeSpan.FromMinutes(20), "https://audio.test/1.mp3", null, "Published", true),
            new Episode(podcast.Id, "Draft episode", null, 2, 1, TimeSpan.FromMinutes(10), "https://audio.test/2.mp3", null, "Draft", false));
        await context.SaveChangesAsync();

        var repository = new EpisodeRepository(context);

        var episodes = await repository.GetByPodcastIdAsync(podcast.Id);

        Assert.Single(episodes);
        Assert.Equal("Episode 1", episodes[0].Title);
    }

    [Fact]
    public async Task SocialRepositories_TrackLikesCommentsAndFollows()
    {
        await using var context = CreateContext();
        var creator = new User("creator@example.com", "creator", "hash");
        var podcast = new Podcast(creator.Id, "Public show", "desc", "Technology", "en", "US", null, null, true);
        context.Users.Add(creator);
        context.Podcasts.Add(podcast);
        await context.SaveChangesAsync();

        var likes = new PodcastLikeRepository(context);
        var comments = new PodcastCommentRepository(context);
        var follows = new PodcastFollowRepository(context);
        var userId = Guid.NewGuid();

        await likes.AddLikeAsync(podcast.Id, userId);
        await comments.AddCommentAsync(podcast.Id, userId, "Great episode");
        await follows.AddFollowAsync(podcast.Id, userId);

        Assert.True(await likes.HasLikedAsync(podcast.Id, userId));
        Assert.Equal(1, await likes.GetLikeCountAsync(podcast.Id));
        Assert.Equal(1, await comments.GetCommentCountAsync(podcast.Id));
        Assert.Equal(1, await follows.GetFollowerCountAsync(podcast.Id));
    }

    [Fact]
    public async Task LiveRoomRepository_CreatesAndJoinsRooms()
    {
        await using var context = CreateContext();
        var host = new User("host@example.com", "host", "hash");
        context.Users.Add(host);
        await context.SaveChangesAsync();

        var repository = new LiveRoomRepository(context);
        var room = await repository.CreateRoomAsync(new LiveRoom(host.Id, "Morning Crew", "Community room", "Technology", "en", null, "scheduled"));

        var joined = await repository.JoinRoomAsync(room.Id, Guid.NewGuid(), "listener");

        Assert.NotNull(room);
        Assert.Equal("Morning Crew", room.Title);
        Assert.NotNull(joined);
        Assert.Equal("listener", joined.Role);
        Assert.Equal(room.Id, joined.RoomId);
    }

    private static EcoCastDbContext CreateContext()
    {
        var options = new DbContextOptionsBuilder<EcoCastDbContext>()
            .UseInMemoryDatabase(Guid.NewGuid().ToString())
            .Options;

        return new EcoCastDbContext(options);
    }
}
