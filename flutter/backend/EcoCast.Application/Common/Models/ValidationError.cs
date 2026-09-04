namespace EcoCast.Application.Common.Models;

public sealed record ValidationError(string PropertyName, string ErrorMessage);
