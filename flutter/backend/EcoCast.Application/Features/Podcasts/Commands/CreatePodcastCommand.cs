using MediatR;
using EcoCast.Application.Features.Podcasts.DTOs;

namespace EcoCast.Application.Features.Podcasts.Commands;

public sealed record CreatePodcastCommand(Guid CreatorId, CreatePodcastRequest Request) : IRequest<PodcastResponse>;
