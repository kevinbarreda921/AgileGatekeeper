using System.ComponentModel.DataAnnotations;

namespace AgileGatekeeper.Models.Security;

/// <summary>Modelo de formulario para crear / editar un rol.</summary>
public sealed class RoleFormModel
{
    public int? Id { get; set; }

    [Required(ErrorMessage = "El código es obligatorio.")]
    [StringLength(50, MinimumLength = 2, ErrorMessage = "El código debe tener entre 2 y 50 caracteres.")]
    [RegularExpression("^[a-zA-Z0-9_]+$", ErrorMessage = "Solo letras, números y guion bajo (sin espacios).")]
    public string Code { get; set; } = string.Empty;

    [Required(ErrorMessage = "El nombre es obligatorio.")]
    [StringLength(100, ErrorMessage = "El nombre no puede superar 100 caracteres.")]
    public string Name { get; set; } = string.Empty;

    [StringLength(255, ErrorMessage = "La descripción no puede superar 255 caracteres.")]
    public string? Description { get; set; }

    public bool IsActive { get; set; } = true;

    public bool IsNew => Id is null;

    public static RoleFormModel FromRole(RoleItem role) => new()
    {
        Id = role.Id,
        Code = role.Code,
        Name = role.Name,
        Description = role.Description,
        IsActive = role.IsActive
    };
}
