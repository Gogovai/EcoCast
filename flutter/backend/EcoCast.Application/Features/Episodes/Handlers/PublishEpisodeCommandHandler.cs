using AutoMapper;
using MediatR;
using EcoCast.Application.Features.Episodes.Commands;
using EcoCast.Application.Features.Episodes.DTOs;
using EcoCast.Domain.Interfaces;
using EcoCast.Shared.Exceptions;

namespace EcoCast.Application.Features.Episodes.Handlers;

public sealed class PublishEpisodeCommandHandler(IEpisodeRepository episodeRepository, IMapper mapper)
    : IRequestHandler<PublishEpisodeCommand, EpisodeResponse>
{
    public async Task<EpisodeResponse> Handle(PublishEpisodeCommand command, CancellationToken cancellationToken)
    {
        var episode = await episodeRepository.GetByIdAsync(command.Id, cancellationToken)
            ?? throw new EcoCast.Shared.Exceptions.ApplicationException("The specified episode does not exist.");
        if (episode.Podcast?.CreatorId != command.CreatorId)
        {
            throw new UnauthorizedAccessException("Only the podcast owner may manage its episodes.");
        }
        episode.Publish();
        episodeRepository.Update(episode);
        await episodeRepository.SaveChangesAsync(cancellationToken);
        return mapper.Map<EpisodeResponse>(episode);
    }
}
