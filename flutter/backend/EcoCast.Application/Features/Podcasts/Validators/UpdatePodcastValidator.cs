using FluentValidation;
using EcoCast.Application.Features.Podcasts.Commands;

namespace EcoCast.Application.Features.Podcasts.Validators;

public sealed class UpdatePodcastValidator : AbstractValidator<UpdatePodcastCommand>
{
    public UpdatePodcastValidator()
    {
        RuleFor(command => command.Request.Title).NotEmpty().MaximumLength(120);
        RuleFor(command => command.Request.Description).MaximumLength(2_000);
        RuleFor(command => command.Request.Category).NotEmpty().MaximumLength(100);
        RuleFor(command => command.Request.Language).NotEmpty().MaximumLength(20);
        RuleFor(command => command.Request.Country).MaximumLength(100);
        RuleFor(command => command.Request.CoverImageUrl).MaximumLength(2_048);
        RuleFor(command => command.Request.BannerImageUrl).MaximumLength(2_048);
    }
}
