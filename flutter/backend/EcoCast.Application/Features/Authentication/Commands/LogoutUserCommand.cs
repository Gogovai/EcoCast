using MediatR;
using EcoCast.Application.Features.Authentication.DTOs;

namespace EcoCast.Application.Features.Authentication.Commands;

public sealed record LogoutUserCommand(Guid UserId, LogoutRequest Request) : IRequest<Unit>;
