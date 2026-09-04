using AutoMapper;
using MediatR;
using EcoCast.Application.Features.Podcasts.Commands;
using EcoCast.Application.Features.Podcasts.DTOs;
using EcoCast.Domain.Interfaces;

namespace EcoCast.Application.Features.Podcasts.Handlers;

public sealed class UpdatePodcastCommandHandler(IPodcastRepository repository, IMapper mapper)
    : IRequestHandler<UpdatePodcastCommand, PodcastResponse>
{
    public async Task<PodcastResponse> Handle(UpdatePodcastCommand command, CancellationToken cancellationToken)
    {
        var podcast = await repository.GetByIdAsync(command.Id, cancellationToken);
        if (podcast is null || podcast.CreatorId != command.CreatorId)
        {
            throw new UnauthorizedAccessException("You are not authorized to modify this podcast.");
        }

        var request = command.Request;
        podcast.UpdateDetails(
            request.Title.Trim(),
            request.Description?.Trim(),
            request.Category.Trim(),
            request.Language.Trim(),
            request.Country?.Trim(),
            request.CoverImageUrl?.Trim(),
            request.BannerImageUrl?.Trim(),
            request.IsPublic);

        repository.Update(podcast);
        await repository.SaveChangesAsync(cancellationToken);
        return mapper.Map<PodcastResponse>(podcast);
    }
}
