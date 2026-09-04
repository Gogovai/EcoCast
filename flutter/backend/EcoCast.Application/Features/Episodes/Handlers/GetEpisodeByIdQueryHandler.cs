using AutoMapper;
using MediatR;
using EcoCast.Application.Features.Episodes.DTOs;
using EcoCast.Application.Features.Episodes.Queries;
using EcoCast.Domain.Interfaces;

namespace EcoCast.Application.Features.Episodes.Handlers;

public sealed class GetEpisodeByIdQueryHandler(IEpisodeRepository repository, IMapper mapper)
    : IRequestHandler<GetEpisodeByIdQuery, EpisodeResponse?>
{
    public async Task<EpisodeResponse?> Handle(GetEpisodeByIdQuery query, CancellationToken cancellationToken)
    {
        var episode = await repository.GetPublicByIdAsync(query.Id, cancellationToken);
        return episode is null ? null : mapper.Map<EpisodeResponse>(episode);
    }
}
