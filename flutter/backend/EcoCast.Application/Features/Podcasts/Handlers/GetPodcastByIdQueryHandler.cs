using AutoMapper;
using MediatR;
using EcoCast.Application.Features.Podcasts.DTOs;
using EcoCast.Application.Features.Podcasts.Queries;
using EcoCast.Domain.Interfaces;

namespace EcoCast.Application.Features.Podcasts.Handlers;

public sealed class GetPodcastByIdQueryHandler(IPodcastRepository repository, IMapper mapper)
    : IRequestHandler<GetPodcastByIdQuery, PodcastResponse?>
{
    public async Task<PodcastResponse?> Handle(GetPodcastByIdQuery query, CancellationToken cancellationToken)
    {
        var podcast = await repository.GetPublicByIdAsync(query.Id, cancellationToken);
        return podcast is null ? null : mapper.Map<PodcastResponse>(podcast);
    }
}
