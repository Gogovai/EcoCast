using MediatR;
using EcoCast.Application.Features.Podcasts.DTOs;

namespace EcoCast.Application.Features.Podcasts.Commands;

public sealed record UpdatePodcastCommand(Guid CreatorId, Guid Id, UpdatePodcastRequest Request) : IRequest<PodcastResponse>;
