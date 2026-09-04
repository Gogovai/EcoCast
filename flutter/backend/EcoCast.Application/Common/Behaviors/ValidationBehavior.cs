using FluentValidation;
using MediatR;
using EcoCast.Shared.Exceptions;

namespace EcoCast.Application.Common.Behaviors;

public sealed class ValidationBehavior<TRequest, TResponse>(
    IEnumerable<IValidator<TRequest>> validators)
    : IPipelineBehavior<TRequest, TResponse>
    where TRequest : notnull
{
    public async Task<TResponse> Handle(
        TRequest request,
        RequestHandlerDelegate<TResponse> next,
        CancellationToken cancellationToken)
    {
        if (!validators.Any())
        {
            return await next();
        }

        var context = new ValidationContext<TRequest>(request);
        var results = await Task.WhenAll(
            validators.Select(validator => validator.ValidateAsync(context, cancellationToken)));
        var errors = results
            .SelectMany(result => result.Errors)
            .Where(error => error is not null)
            .Select(error => $"{error.PropertyName}: {error.ErrorMessage}")
            .Distinct()
            .ToArray();

        if (errors.Length > 0)
        {
            throw new EcoCast.Shared.Exceptions.ApplicationException(
                "One or more validation errors occurred.",
                errors);
        }

        return await next();
    }
}
