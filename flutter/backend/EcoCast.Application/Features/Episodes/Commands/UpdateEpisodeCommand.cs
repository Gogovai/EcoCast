using MediatR;
using EcoCast.Application.Features.Episodes.DTOs;

namespace EcoCast.Application.Features.Episodes.Commands;

public sealed record UpdateEpisodeCommand(Guid CreatorId, Guid Id, UpdateEpisodeRequest Request) : IRequest<EpisodeResponse>;
