namespace EcoCast.Shared.Responses;

public sealed record ApiErrorResponse(
    bool Success,
    string Message,
    IReadOnlyCollection<string> Errors,
    DateTimeOffset Timestamp)
{
    public static ApiErrorResponse Create(string message, IEnumerable<string> errors) =>
        new(false, message, errors.ToArray(), DateTimeOffset.UtcNow);
}
