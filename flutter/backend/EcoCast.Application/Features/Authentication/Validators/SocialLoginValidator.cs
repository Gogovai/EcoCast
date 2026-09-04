using FluentValidation;
using EcoCast.Application.Features.Authentication.Commands;

namespace EcoCast.Application.Features.Authentication.Validators;

public sealed class SocialLoginValidator : AbstractValidator<SocialLoginUserCommand>
{
    public SocialLoginValidator()
    {
        RuleFor(command => command.Request.Provider)
            .NotEmpty()
            .Must(provider => provider is "google" or "apple")
            .WithMessage("Provider must be 'google' or 'apple'.");
        RuleFor(command => command.Request.IdToken)
            .NotEmpty()
            .WithMessage("The identity token is required.");
        RuleFor(command => command.Request.DisplayName)
            .MaximumLength(100);
    }
}
