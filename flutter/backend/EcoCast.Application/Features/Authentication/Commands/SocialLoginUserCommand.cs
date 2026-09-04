using MediatR;
using EcoCast.Application.Features.Authentication.DTOs;

namespace EcoCast.Application.Features.Authentication.Commands;

public sealed record SocialLoginUserCommand(SocialLoginRequest Request) : IRequest<AuthenticationResponse>;
