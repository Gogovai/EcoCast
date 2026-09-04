using AutoMapper;
using MediatR;
using EcoCast.Application.Features.Episodes.DTOs;
using EcoCast.Application.Features.Episodes.Queries;
using EcoCast.Domain.Interfaces;

namespace EcoCast.Application.Features.Episodes.Handlers;

public sealed class GetPodcastEpisodesQueryHandler(IEpisodeRepository repository, IMapper mapper)
    : IRequestHandler<GetPodcastEpisodesQuery, IReadOnlyList<EpisodeResponse>>
{
    public async Task<IReadOnlyList<EpisodeResponse>> Handle(GetPodcastEpisodesQuery query, CancellationToken cancellationToken)
    {
        var episodes = await repository.GetByPodcastIdAsync(query.PodcastId, cancellationToken);
        return mapper.Map<IReadOnlyList<EpisodeResponse>>(episodes);
    }
}
