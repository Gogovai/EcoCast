using System.Net;
using System.Text.Json;
using EcoCast.Shared.Exceptions;
using EcoCast.Shared.Responses;

namespace EcoCast.API.Middleware;

public sealed class GlobalExceptionMiddleware(
    RequestDelegate next,
    ILogger<GlobalExceptionMiddleware> logger)
{
    public async Task InvokeAsync(HttpContext context)
    {
        try
        {
            await next(context);
        }
        catch (Exception exception)
        {
            logger.LogError(exception, "Unhandled HTTP exception for {Path}", context.Request.Path);
            await WriteErrorAsync(context, exception);
        }
    }

    private static async Task WriteErrorAsync(HttpContext context, Exception exception)
    {
        var (statusCode, message, errors) = exception switch
        {
            EcoCast.Shared.Exceptions.ApplicationException applicationException =>
                (HttpStatusCode.BadRequest, applicationException.Message, applicationException.Errors),
            EcoCast.Shared.Exceptions.ConflictException conflictException =>
                (HttpStatusCode.Conflict, conflictException.Message, Array.Empty<string>()),
            UnauthorizedAccessException unauthorizedException =>
                (HttpStatusCode.Unauthorized, unauthorizedException.Message, Array.Empty<string>()),
            _ =>
                (HttpStatusCode.InternalServerError, "An unexpected error occurred.", Array.Empty<string>())
        };

        context.Response.StatusCode = (int)statusCode;
        context.Response.ContentType = "application/json";
        var response = ApiErrorResponse.Create(message, errors);
        await context.Response.WriteAsync(JsonSerializer.Serialize(response));
    }
}
