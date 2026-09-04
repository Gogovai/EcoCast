using MediatR;
using EcoCast.Application.Features.Episodes.DTOs;

namespace EcoCast.Application.Features.Episodes.Queries;

public sealed record GetPodcastEpisodesQuery(Guid PodcastId) : IRequest<IReadOnlyList<EpisodeResponse>>;
