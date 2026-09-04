using MediatR;
using EcoCast.Application.Features.Podcasts.DTOs;

namespace EcoCast.Application.Features.Podcasts.Queries;

public sealed record GetPublicPodcastsQuery : IRequest<IReadOnlyList<PodcastResponse>>;
