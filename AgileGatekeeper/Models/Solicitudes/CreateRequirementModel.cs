using System.ComponentModel.DataAnnotations;

namespace AgileGatekeeper.Models.Solicitudes;

/// <summary>Modelo de formulario para registrar una nueva solicitud de requerimiento.</summary>
public sealed class CreateRequirementModel
{
    [Required(ErrorMessage = "El título del requerimiento es obligatorio.")]
    [StringLength(200, MinimumLength = 4, ErrorMessage = "El título debe tener entre 4 y 200 caracteres.")]
    public string Title { get; set; } = string.Empty;

    public List<RequirementDraftItem> Details { get; set; } = new()
    {
        new RequirementDraftItem()
    };
}

public sealed class RequirementDraftItem
{
    public Guid Key { get; } = Guid.NewGuid();
    public string Description { get; set; } = string.Empty;
}
