using FluentValidation;
using EcoCast.Application.Features.Authentication.Commands;

namespace EcoCast.Application.Features.Authentication.Validators;

public sealed class LogoutValidator : AbstractValidator<LogoutUserCommand>
{
    public LogoutValidator()
    {
        RuleFor(command => command.Request.RefreshToken)
            .NotEmpty()
            .MaximumLength(512);
    }
}
