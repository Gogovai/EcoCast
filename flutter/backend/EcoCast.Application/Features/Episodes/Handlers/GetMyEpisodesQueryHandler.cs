using AutoMapper;
using MediatR;
using EcoCast.Application.Features.Episodes.DTOs;
using EcoCast.Application.Features.Episodes.Queries;
using EcoCast.Domain.Interfaces;

namespace EcoCast.Application.Features.Episodes.Handlers;

public sealed class GetMyEpisodesQueryHandler(IEpisodeRepository repository, IMapper mapper)
    : IRequestHandler<GetMyEpisodesQuery, IReadOnlyList<EpisodeResponse>>
{
    public async Task<IReadOnlyList<EpisodeResponse>> Handle(GetMyEpisodesQuery query, CancellationToken cancellationToken)
    {
        var episodes = await repository.GetByCreatorIdAsync(query.CreatorId, cancellationToken);
        return mapper.Map<IReadOnlyList<EpisodeResponse>>(episodes);
    }
}
