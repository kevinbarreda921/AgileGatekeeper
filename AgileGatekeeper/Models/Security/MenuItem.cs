namespace AgileGatekeeper.Models.Security;

/// <summary>
/// Opción de navegación proveniente de security.menu.
/// Los nodos padre (agrupadores) tienen <see cref="Route"/> nulo y contienen <see cref="Children"/>.
/// </summary>
public sealed class MenuItem
{
    public int Id { get; init; }
    public int? ParentId { get; init; }
    public string Code { get; init; } = string.Empty;
    public string Title { get; init; } = string.Empty;
    public string Icon { get; init; } = "circle";
    public string? Route { get; init; }
    public short Order { get; init; }
    public List<MenuItem> Children { get; } = new();

    public bool IsGroup => Route is null;
    public bool HasChildren => Children.Count > 0;
}
