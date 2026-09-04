using MediatR;
using EcoCast.Application.Features.Users.DTOs;

namespace EcoCast.Application.Features.Users.Queries;

public sealed record GetCurrentUserQuery(Guid UserId) : IRequest<CurrentUserResponse>;
