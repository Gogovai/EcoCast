namespace EcoCast.Shared.Exceptions;

public class ApplicationException(string message, IReadOnlyCollection<string>? errors = null)
    : Exception(message)
{
    public IReadOnlyCollection<string> Errors { get; } = errors ?? [];
}
