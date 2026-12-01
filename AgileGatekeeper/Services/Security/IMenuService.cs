using AgileGatekeeper.Models.Security;

namespace AgileGatekeeper.Services.Security;

/// <summary>
/// Menú dinámico basado en la configuración de base de datos (security.menu / security.rol_menu).
/// Ningún rol se codifica en duro: los permisos se resuelven siempre desde SQL Server.
/// </summary>
public interface IMenuService
{
    /// <summary>Se dispara cuando el menú del usuario actual debe volver a renderizarse.</summary>
    event Action? OnMenuChanged;

    /// <summary>Árbol de menú permitido para el usuario autenticado (según todos sus roles activos).</summary>
    Task<IReadOnlyList<MenuItem>> GetCurrentUserMenuAsync(CancellationToken cancellationToken = default);

    /// <summary>
    /// Indica si el usuario actual puede acceder a la ruta. Las rutas que no están registradas
    /// en security.menu se consideran públicas para usuarios autenticados.
    /// </summary>
    Task<bool> CanAccessRouteAsync(string relativePath, CancellationToken cancellationToken = default);

    /// <summary>Catálogo completo de menús activos en forma de árbol.</summary>
    Task<IReadOnlyList<MenuItem>> GetMenuCatalogAsync(CancellationToken cancellationToken = default);

    Task<IReadOnlyCollection<int>> GetMenuIdsByRoleAsync(int roleId, CancellationToken cancellationToken = default);

    Task<OperationResult> SaveRoleMenusAsync(int roleId, IEnumerable<int> menuIds, CancellationToken cancellationToken = default);

    /// <summary>Descarta la caché del circuito y notifica a los suscriptores.</summary>
    void InvalidateCache();
}
