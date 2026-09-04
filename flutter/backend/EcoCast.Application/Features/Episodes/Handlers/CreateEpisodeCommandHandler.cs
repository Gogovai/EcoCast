using AutoMapper;
using MediatR;
using EcoCast.Application.Features.Episodes.Commands;
using EcoCast.Application.Features.Episodes.DTOs;
using EcoCast.Domain.Entities;
using EcoCast.Domain.Interfaces;
using EcoCast.Shared.Exceptions;

namespace EcoCast.Application.Features.Episodes.Handlers;

public sealed class CreateEpisodeCommandHandler(
    IEpisodeRepository episodeRepository,
    IPodcastRepository podcastRepository,
    IMapper mapper)
    : IRequestHandler<CreateEpisodeCommand, EpisodeResponse>
{
    public async Task<EpisodeResponse> Handle(CreateEpisodeCommand command, CancellationToken cancellationToken)
    {
        var podcast = await podcastRepository.GetByIdAsync(command.Request.PodcastId, cancellationToken)
            ?? throw new EcoCast.Shared.Exceptions.ApplicationException("The specified podcast does not exist.");
        EnsureOwner(podcast.CreatorId, command.CreatorId);
        var request = command.Request;
        var episode = new Episode(
            request.PodcastId,
            request.Title.Trim(),
            request.Description?.Trim(),
            request.EpisodeNumber,
            request.SeasonNumber,
            request.Duration,
            request.AudioUrl.Trim(),
            request.ThumbnailUrl?.Trim(),
            request.Status.Trim(),
            false);
        await episodeRepository.AddAsync(episode, cancellationToken);
        await episodeRepository.SaveChangesAsync(cancellationToken);
        return mapper.Map<EpisodeResponse>(episode);
    }

    private static void EnsureOwner(Guid ownerId, Guid creatorId)
    {
        if (ownerId != creatorId)
        {
            throw new UnauthorizedAccessException("Only the podcast owner may manage its episodes.");
        }
    }
}
