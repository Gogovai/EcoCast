using MediatR;
using EcoCast.Application.Features.Episodes.Commands;
using EcoCast.Domain.Interfaces;
using EcoCast.Shared.Exceptions;

namespace EcoCast.Application.Features.Episodes.Handlers;

public sealed class DeleteEpisodeCommandHandler(IEpisodeRepository episodeRepository)
    : IRequestHandler<DeleteEpisodeCommand>
{
    public async Task Handle(DeleteEpisodeCommand command, CancellationToken cancellationToken)
    {
        var episode = await episodeRepository.GetByIdAsync(command.Id, cancellationToken)
            ?? throw new EcoCast.Shared.Exceptions.ApplicationException("The specified episode does not exist.");
        if (episode.Podcast?.CreatorId != command.CreatorId)
        {
            throw new UnauthorizedAccessException("Only the podcast owner may manage its episodes.");
        }
        episodeRepository.Remove(episode);
        await episodeRepository.SaveChangesAsync(cancellationToken);
    }
}
