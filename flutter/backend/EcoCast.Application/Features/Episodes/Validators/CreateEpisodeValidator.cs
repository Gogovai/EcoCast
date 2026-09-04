using FluentValidation;
using EcoCast.Application.Features.Episodes.Commands;

namespace EcoCast.Application.Features.Episodes.Validators;

public sealed class CreateEpisodeValidator : AbstractValidator<CreateEpisodeCommand>
{
    public CreateEpisodeValidator()
    {
        RuleFor(command => command.Request.PodcastId).NotEmpty();
        RuleFor(command => command.Request.Title).NotEmpty().MaximumLength(150);
        RuleFor(command => command.Request.Description).MaximumLength(3_000);
        RuleFor(command => command.Request.EpisodeNumber).GreaterThan(0);
        RuleFor(command => command.Request.SeasonNumber).GreaterThanOrEqualTo(0);
        RuleFor(command => command.Request.Duration).GreaterThan(TimeSpan.Zero);
        RuleFor(command => command.Request.AudioUrl).NotEmpty().MaximumLength(2_048);
        RuleFor(command => command.Request.ThumbnailUrl).MaximumLength(2_048);
        RuleFor(command => command.Request.Status).NotEmpty().MaximumLength(30);
    }
}
