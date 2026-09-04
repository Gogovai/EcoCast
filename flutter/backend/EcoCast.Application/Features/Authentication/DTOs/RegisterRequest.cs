namespace EcoCast.Application.Features.Authentication.DTOs;

public sealed record RegisterRequest(string Email, string Username, string Password, string DisplayName);
