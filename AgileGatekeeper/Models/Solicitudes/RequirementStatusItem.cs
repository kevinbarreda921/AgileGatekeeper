namespace AgileGatekeeper.Models.Solicitudes;

/// <summary>Estado del catálogo backlog.estado_requerimiento.</summary>
public sealed class RequirementStatusItem
{
    public int Id { get; init; }
    public string Code { get; init; } = string.Empty;
    public string Name { get; init; } = string.Empty;
    public string? Description { get; init; }
    public string Color { get; init; } = "slate";
    public short Order { get; init; }
}
