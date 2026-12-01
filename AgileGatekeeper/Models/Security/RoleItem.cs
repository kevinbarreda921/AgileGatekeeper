namespace AgileGatekeeper.Models.Security;

/// <summary>Rol del sistema (security.rol) con métricas de uso.</summary>
public sealed class RoleItem
{
    public int Id { get; init; }
    public string Code { get; init; } = string.Empty;
    public string Name { get; init; } = string.Empty;
    public string? Description { get; init; }
    public bool IsActive { get; init; }
    public DateTime CreatedAt { get; init; }
    public int UserCount { get; init; }
    public int MenuCount { get; init; }
}
