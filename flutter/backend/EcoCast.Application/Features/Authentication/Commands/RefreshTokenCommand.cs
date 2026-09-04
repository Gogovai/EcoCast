using MediatR;
using EcoCast.Application.Features.Authentication.DTOs;

namespace EcoCast.Application.Features.Authentication.Commands;

public sealed record RefreshTokenCommand(RefreshTokenRequest Request) : IRequest<AuthenticationResponse>;
