using FluentValidation;
using EcoCast.Application.Features.Authentication.Commands;

namespace EcoCast.Application.Features.Authentication.Validators;

public sealed class LoginValidator : AbstractValidator<LoginUserCommand>
{
    public LoginValidator()
    {
        RuleFor(command => command.Request.Email)
            .NotEmpty()
            .EmailAddress()
            .MaximumLength(320);
        RuleFor(command => command.Request.Password)
            .NotEmpty();
    }
}
