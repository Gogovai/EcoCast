using MediatR;
using EcoCast.Application.Features.Podcasts.Commands;
using EcoCast.Domain.Interfaces;

namespace EcoCast.Application.Features.Podcasts.Handlers;

public sealed class DeletePodcastCommandHandler(IPodcastRepository repository)
    : IRequestHandler<DeletePodcastCommand>
{
    public async Task Handle(DeletePodcastCommand command, CancellationToken cancellationToken)
    {
        var podcast = await repository.GetByIdAsync(command.Id, cancellationToken);
        if (podcast is null || podcast.CreatorId != command.CreatorId)
        {
            throw new UnauthorizedAccessException("You are not authorized to delete this podcast.");
        }

        repository.Remove(podcast);
        await repository.SaveChangesAsync(cancellationToken);
    }
}
