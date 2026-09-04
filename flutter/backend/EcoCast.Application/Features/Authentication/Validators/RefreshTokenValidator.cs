using FluentValidation;
using EcoCast.Application.Features.Authentication.Commands;

namespace EcoCast.Application.Features.Authentication.Validators;

public sealed class RefreshTokenValidator : AbstractValidator<RefreshTokenCommand>
{
    public RefreshTokenValidator()
    {
        RuleFor(command => command.Request.RefreshToken)
            .NotEmpty()
            .MaximumLength(512);
    }
}
