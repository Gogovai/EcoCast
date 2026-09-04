using FluentValidation;
using EcoCast.Application.Features.Authentication.Commands;

namespace EcoCast.Application.Features.Authentication.Validators;

public sealed class RegisterValidator : AbstractValidator<RegisterUserCommand>
{
    public RegisterValidator()
    {
        RuleFor(command => command.Request.Email)
            .NotEmpty()
            .EmailAddress()
            .MaximumLength(320);
        RuleFor(command => command.Request.Username)
            .NotEmpty()
            .Matches("^[a-zA-Z0-9_]+$")
            .Length(3, 50);
        RuleFor(command => command.Request.Password)
            .NotEmpty()
            .MinimumLength(8)
            .Matches("[A-Z]")
            .Matches("[a-z]")
            .Matches("[0-9]");
        RuleFor(command => command.Request.DisplayName)
            .NotEmpty()
            .MaximumLength(100);
    }
}
