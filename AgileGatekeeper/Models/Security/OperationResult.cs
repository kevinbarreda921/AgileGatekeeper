namespace AgileGatekeeper.Models.Security;

/// <summary>Resultado de una operación de escritura (guardar / actualizar).</summary>
public sealed record OperationResult(bool Succeeded, string? ErrorMessage = null, int? Id = null)
{
    public static OperationResult Ok(int? id = null) => new(true, null, id);
    public static OperationResult Fail(string message) => new(false, message);
}
