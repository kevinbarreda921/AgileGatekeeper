namespace AgileGatekeeper.Models.Security;

/// <summary>Usuario con el resumen de sus roles activos.</summary>
public sealed class UserRoleSummary
{
    public int UserId { get; init; }
    public string FullName { get; init; } = string.Empty;
    public string Email { get; init; } = string.Empty;
    public string? AvatarUrl { get; init; }
    public bool IsActive { get; init; }
    public DateTime? LastLogin { get; init; }
    public string Roles { get; init; } = string.Empty;

    public string Initials =>
        string.Concat(FullName.Split(' ', StringSplitOptions.RemoveEmptyEntries).Take(2).Select(p => char.ToUpperInvariant(p[0])));
}
