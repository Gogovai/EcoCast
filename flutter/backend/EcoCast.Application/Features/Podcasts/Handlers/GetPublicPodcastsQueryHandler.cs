using AutoMapper;
using MediatR;
using EcoCast.Application.Features.Podcasts.DTOs;
using EcoCast.Application.Features.Podcasts.Queries;
using EcoCast.Domain.Interfaces;

namespace EcoCast.Application.Features.Podcasts.Handlers;

public sealed class GetPublicPodcastsQueryHandler(IPodcastRepository repository, IMapper mapper)
    : IRequestHandler<GetPublicPodcastsQuery, IReadOnlyList<PodcastResponse>>
{
    public async Task<IReadOnlyList<PodcastResponse>> Handle(GetPublicPodcastsQuery query, CancellationToken cancellationToken)
    {
        var podcasts = await repository.GetPublicAsync(cancellationToken);
        return mapper.Map<IReadOnlyList<PodcastResponse>>(podcasts);
    }
}
