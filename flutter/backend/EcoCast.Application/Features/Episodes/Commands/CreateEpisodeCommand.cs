using MediatR;
using EcoCast.Application.Features.Episodes.DTOs;

namespace EcoCast.Application.Features.Episodes.Commands;

public sealed record CreateEpisodeCommand(Guid CreatorId, CreateEpisodeRequest Request) : IRequest<EpisodeResponse>;
