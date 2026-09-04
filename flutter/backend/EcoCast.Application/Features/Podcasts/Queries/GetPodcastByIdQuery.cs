using MediatR;
using EcoCast.Application.Features.Podcasts.DTOs;

namespace EcoCast.Application.Features.Podcasts.Queries;

public sealed record GetPodcastByIdQuery(Guid Id) : IRequest<PodcastResponse?>;
