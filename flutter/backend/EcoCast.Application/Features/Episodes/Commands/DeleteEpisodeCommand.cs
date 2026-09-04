using MediatR;

namespace EcoCast.Application.Features.Episodes.Commands;

public sealed record DeleteEpisodeCommand(Guid CreatorId, Guid Id) : IRequest;
