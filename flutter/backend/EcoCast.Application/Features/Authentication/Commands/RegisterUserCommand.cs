using MediatR;
using EcoCast.Application.Features.Authentication.DTOs;

namespace EcoCast.Application.Features.Authentication.Commands;

public sealed record RegisterUserCommand(RegisterRequest Request) : IRequest<AuthenticationResponse>;
