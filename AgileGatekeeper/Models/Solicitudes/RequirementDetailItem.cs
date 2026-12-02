namespace AgileGatekeeper.Models.Solicitudes;

/// <summary>Detalle individual dentro de un requerimiento (backlog.requerimiento_detalle).</summary>
public sealed class RequirementDetailItem
{
    public int Id { get; init; }
    public int RequirementId { get; init; }
    public short Order { get; init; }
    public string Description { get; init; } = string.Empty;
    public int StatusId { get; set; }
    public string StatusCode { get; set; } = string.Empty;
    public string StatusName { get; set; } = string.Empty;
    public string StatusColor { get; set; } = "slate";
}

/// <summary>Requerimiento completo con sus detalles asociados.</summary>
public sealed class RequirementFullDetail
{
    public RequirementSummary Header { get; init; } = new();
    public List<RequirementDetailItem> Details { get; init; } = new();
}
