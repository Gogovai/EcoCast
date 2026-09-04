using FluentValidation;
using MediatR;
using Microsoft.Extensions.Logging.Abstractions;
using EcoCast.Application.Common.Behaviors;
using EcoCast.Shared.Exceptions;
using Xunit;

namespace EcoCast.Tests.Application;

public sealed class PipelineTests
{
    [Fact]
    public async Task ValidationBehavior_throws_for_invalid_request()
    {
        var behavior = new ValidationBehavior<TestRequest, string>(
            [new TestRequestValidator()]);

        var exception = await Assert.ThrowsAsync<EcoCast.Shared.Exceptions.ApplicationException>(() =>
            behavior.Handle(new TestRequest(string.Empty), () => Task.FromResult("handled"), CancellationToken.None));

        Assert.Contains("Value: Value is required.", exception.Errors);
    }

    [Fact]
    public async Task ValidationBehavior_calls_handler_for_valid_request()
    {
        var behavior = new ValidationBehavior<TestRequest, string>(
            [new TestRequestValidator()]);

        var result = await behavior.Handle(
            new TestRequest("valid"),
            () => Task.FromResult("handled"),
            CancellationToken.None);

        Assert.Equal("handled", result);
    }

    [Fact]
    public async Task LoggingBehavior_preserves_handler_result()
    {
        var behavior = new LoggingBehavior<TestRequest, string>(
            NullLogger<LoggingBehavior<TestRequest, string>>.Instance);

        var result = await behavior.Handle(
            new TestRequest("valid"),
            () => Task.FromResult("handled"),
            CancellationToken.None);

        Assert.Equal("handled", result);
    }

    [Fact]
    public async Task ExceptionHandlingBehavior_rethrows_handler_exception()
    {
        var behavior = new ExceptionHandlingBehavior<TestRequest, string>(
            NullLogger<ExceptionHandlingBehavior<TestRequest, string>>.Instance);

        await Assert.ThrowsAsync<InvalidOperationException>(() =>
            behavior.Handle(
                new TestRequest("valid"),
                () => throw new InvalidOperationException("failure"),
                CancellationToken.None));
    }

    private sealed record TestRequest(string Value) : IRequest<string>;

    private sealed class TestRequestValidator : AbstractValidator<TestRequest>
    {
        public TestRequestValidator()
        {
            RuleFor(request => request.Value)
                .NotEmpty()
                .WithMessage("Value is required.");
        }
    }
}
