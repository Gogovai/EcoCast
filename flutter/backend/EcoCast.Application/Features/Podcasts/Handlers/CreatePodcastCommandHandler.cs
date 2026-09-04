using AutoMapper;
using MediatR;
using EcoCast.Application.Features.Podcasts.Commands;
using EcoCast.Application.Features.Podcasts.DTOs;
using EcoCast.Domain.Entities;
using EcoCast.Domain.Interfaces;

namespace EcoCast.Application.Features.Podcasts.Handlers;

public sealed class CreatePodcastCommandHandler(IPodcastRepository repository, IMapper mapper)
    : IRequestHandler<CreatePodcastCommand, PodcastResponse>
{
    public async Task<PodcastResponse> Handle(CreatePodcastCommand command, CancellationToken cancellationToken)
    {
        var request = command.Request;
        var podcast = new Podcast(
            command.CreatorId,
            request.Title.Trim(),
            request.Description?.Trim(),
            request.Category.Trim(),
            request.Language.Trim(),
            request.Country?.Trim(),
            request.CoverImageUrl?.Trim(),
            request.BannerImageUrl?.Trim(),
            request.IsPublic);

        await repository.AddAsync(podcast, cancellationToken);
        await repository.SaveChangesAsync(cancellationToken);
        return mapper.Map<PodcastResponse>(podcast);
    }
}
