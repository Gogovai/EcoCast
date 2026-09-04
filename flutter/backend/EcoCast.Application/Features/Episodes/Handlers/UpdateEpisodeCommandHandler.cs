using AutoMapper;
using MediatR;
using EcoCast.Application.Features.Episodes.Commands;
using EcoCast.Application.Features.Episodes.DTOs;
using EcoCast.Domain.Interfaces;
using EcoCast.Shared.Exceptions;

namespace EcoCast.Application.Features.Episodes.Handlers;

public sealed class UpdateEpisodeCommandHandler(IEpisodeRepository episodeRepository, IMapper mapper)
    : IRequestHandler<UpdateEpisodeCommand, EpisodeResponse>
{
    public async Task<EpisodeResponse> Handle(UpdateEpisodeCommand command, CancellationToken cancellationToken)
    {
        var episode = await episodeRepository.GetByIdAsync(command.Id, cancellationToken)
            ?? throw new EcoCast.Shared.Exceptions.ApplicationException("The specified episode does not exist.");
        EnsureOwner(episode, command.CreatorId);
        var request = command.Request;
        episode.UpdateDetails(
            request.Title.Trim(), request.Description?.Trim(), request.EpisodeNumber, request.SeasonNumber,
            request.Duration, request.AudioUrl.Trim(), request.ThumbnailUrl?.Trim(), request.Status.Trim());
        episodeRepository.Update(episode);
        await episodeRepository.SaveChangesAsync(cancellationToken);
        return mapper.Map<EpisodeResponse>(episode);
    }

    private static void EnsureOwner(Domain.Entities.Episode episode, Guid creatorId)
    {
        if (episode.Podcast?.CreatorId != creatorId)
        {
            throw new UnauthorizedAccessException("Only the podcast owner may manage its episodes.");
        }
    }
}
