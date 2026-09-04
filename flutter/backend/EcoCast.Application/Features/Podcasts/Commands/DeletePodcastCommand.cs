using MediatR;

namespace EcoCast.Application.Features.Podcasts.Commands;

public sealed record DeletePodcastCommand(Guid CreatorId, Guid Id) : IRequest;
