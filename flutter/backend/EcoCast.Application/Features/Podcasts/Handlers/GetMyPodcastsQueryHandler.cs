using AutoMapper;
using MediatR;
using EcoCast.Application.Features.Podcasts.DTOs;
using EcoCast.Application.Features.Podcasts.Queries;
using EcoCast.Domain.Interfaces;

namespace EcoCast.Application.Features.Podcasts.Handlers;

public sealed class GetMyPodcastsQueryHandler(IPodcastRepository repository, IMapper mapper)
    : IRequestHandler<GetMyPodcastsQuery, IReadOnlyList<PodcastResponse>>
{
    public async Task<IReadOnlyList<PodcastResponse>> Handle(GetMyPodcastsQuery query, CancellationToken cancellationToken)
    {
        var podcasts = await repository.GetByCreatorIdAsync(query.CreatorId, cancellationToken);
        return mapper.Map<IReadOnlyList<PodcastResponse>>(podcasts);
    }
}
