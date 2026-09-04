using MediatR;
using EcoCast.Application.Features.Episodes.DTOs;

namespace EcoCast.Application.Features.Episodes.Commands;

public sealed record PublishEpisodeCommand(Guid CreatorId, Guid Id) : IRequest<EpisodeResponse>;
