using System.Data;
using AgileGatekeeper.Models.Security;
using AgileGatekeeper.Services.Auth;
using AgileGatekeeper.Services.Database;
using Dapper;

namespace AgileGatekeeper.Services.Security;

public sealed class MenuService : IMenuService, IDisposable
{
    private readonly IDbConnectionFactory _connectionFactory;
    private readonly IAuthService _authService;
    private readonly SemaphoreSlim _loadLock = new(1, 1);

    // Caché por circuito (servicio Scoped)
    private List<MenuRow>? _userMenuRows;
    private int? _cachedUserId;
    private List<MenuRow>? _catalogRows;

    public event Action? OnMenuChanged;

    public MenuService(IDbConnectionFactory connectionFactory, IAuthService authService)
    {
        _connectionFactory = connectionFactory;
        _authService = authService;
        _authService.OnAuthStateChanged += HandleAuthStateChanged;
    }

    public async Task<IReadOnlyList<MenuItem>> GetCurrentUserMenuAsync(CancellationToken cancellationToken = default)
    {
        var rows = await GetUserMenuRowsAsync(cancellationToken);
        return BuildTree(rows, pruneEmptyGroups: true);
    }

    public async Task<bool> CanAccessRouteAsync(string relativePath, CancellationToken cancellationToken = default)
    {
        if (!_authService.IsAuthenticated)
        {
            return false;
        }

        var path = NormalizePath(relativePath);
        var catalog = await GetCatalogRowsAsync(cancellationToken);

        var protectingRoutes = catalog
            .Where(row => row.vc_ruta is not null && RouteMatches(path, row.vc_ruta))
            .Select(row => row.vc_ruta!)
            .ToHashSet(StringComparer.OrdinalIgnoreCase);

        // Ruta no registrada en security.menu => libre para cualquier usuario autenticado
        if (protectingRoutes.Count == 0)
        {
            return true;
        }

        var userRows = await GetUserMenuRowsAsync(cancellationToken);
        return userRows.Any(row => row.vc_ruta is not null && protectingRoutes.Contains(row.vc_ruta));
    }

    public async Task<IReadOnlyList<MenuItem>> GetMenuCatalogAsync(CancellationToken cancellationToken = default)
    {
        var rows = await GetCatalogRowsAsync(cancellationToken);
        return BuildTree(rows, pruneEmptyGroups: false);
    }

    public async Task<IReadOnlyCollection<int>> GetMenuIdsByRoleAsync(int roleId, CancellationToken cancellationToken = default)
    {
        using var connection = _connectionFactory.CreateConnection();
        var ids = await connection.QueryAsync<int>(new CommandDefinition(
            "security.sp_listar_menu_por_rol",
            new { in_rol_id = roleId },
            commandType: CommandType.StoredProcedure,
            cancellationToken: cancellationToken));

        return ids.ToHashSet();
    }

    public async Task<OperationResult> SaveRoleMenusAsync(int roleId, IEnumerable<int> menuIds, CancellationToken cancellationToken = default)
    {
        try
        {
            var parameters = new DynamicParameters();
            parameters.Add("@in_rol_id", roleId, DbType.Int32);
            parameters.Add("@vc_menu_ids", string.Join(',', menuIds.Distinct()), DbType.AnsiString);
            parameters.Add("@vc_usuario", _authService.CurrentUser.Email, DbType.AnsiString);

            using var connection = _connectionFactory.CreateConnection();
            await connection.ExecuteAsync(new CommandDefinition(
                "security.sp_guardar_menu_rol",
                parameters,
                commandType: CommandType.StoredProcedure,
                cancellationToken: cancellationToken));

            InvalidateCache();
            return OperationResult.Ok(roleId);
        }
        catch (Exception ex)
        {
            return OperationResult.Fail(SqlErrorTranslator.Translate(ex, "No se pudo guardar la configuración del menú."));
        }
    }

    public void InvalidateCache()
    {
        _userMenuRows = null;
        _cachedUserId = null;
        _catalogRows = null;
        OnMenuChanged?.Invoke();
    }

    // ------------------------------------------------------------------
    // Carga con caché
    // ------------------------------------------------------------------

    private async Task<List<MenuRow>> GetUserMenuRowsAsync(CancellationToken cancellationToken)
    {
        if (!_authService.IsAuthenticated)
        {
            return new List<MenuRow>();
        }

        var userId = _authService.CurrentUser.Id;
        if (_userMenuRows is not null && _cachedUserId == userId)
        {
            return _userMenuRows;
        }

        await _loadLock.WaitAsync(cancellationToken);
        try
        {
            if (_userMenuRows is null || _cachedUserId != userId)
            {
                using var connection = _connectionFactory.CreateConnection();
                var rows = await connection.QueryAsync<MenuRow>(new CommandDefinition(
                    "security.sp_listar_menu_por_usuario",
                    new { in_usuario_id = userId },
                    commandType: CommandType.StoredProcedure,
                    cancellationToken: cancellationToken));

                _userMenuRows = rows.ToList();
                _cachedUserId = userId;
            }

            return _userMenuRows;
        }
        finally
        {
            _loadLock.Release();
        }
    }

    private async Task<List<MenuRow>> GetCatalogRowsAsync(CancellationToken cancellationToken)
    {
        if (_catalogRows is not null)
        {
            return _catalogRows;
        }

        await _loadLock.WaitAsync(cancellationToken);
        try
        {
            if (_catalogRows is null)
            {
                using var connection = _connectionFactory.CreateConnection();
                var rows = await connection.QueryAsync<MenuRow>(new CommandDefinition(
                    "security.sp_listar_menu",
                    commandType: CommandType.StoredProcedure,
                    cancellationToken: cancellationToken));

                _catalogRows = rows.ToList();
            }

            return _catalogRows;
        }
        finally
        {
            _loadLock.Release();
        }
    }

    // ------------------------------------------------------------------
    // Utilidades
    // ------------------------------------------------------------------

    private static IReadOnlyList<MenuItem> BuildTree(IEnumerable<MenuRow> rows, bool pruneEmptyGroups)
    {
        var items = rows
            .OrderBy(row => row.si_orden)
            .Select(row => new MenuItem
            {
                Id = row.in_menu_id,
                ParentId = row.in_menu_padre_id,
                Code = row.vc_codigo,
                Title = row.vc_titulo,
                Icon = row.vc_icono,
                Route = row.vc_ruta,
                Order = row.si_orden
            })
            .ToList();

        var lookup = items.ToDictionary(item => item.Id);
        var roots = new List<MenuItem>();

        foreach (var item in items)
        {
            if (item.ParentId is null)
            {
                roots.Add(item);
            }
            else if (lookup.TryGetValue(item.ParentId.Value, out var parent))
            {
                parent.Children.Add(item);
            }
            // Huérfanos (padre inactivo / no permitido) se descartan intencionalmente
        }

        return pruneEmptyGroups
            ? roots.Where(item => !item.IsGroup || item.HasChildren).ToList()
            : roots;
    }

    private static string NormalizePath(string relativePath)
    {
        var path = relativePath ?? string.Empty;
        var cut = path.IndexOfAny(new[] { '?', '#' });
        if (cut >= 0)
        {
            path = path[..cut];
        }

        return path.Trim('/');
    }

    private static bool RouteMatches(string path, string route)
    {
        var cleanRoute = route.Trim('/');
        if (cleanRoute.Length == 0)
        {
            return path.Length == 0;
        }

        return path.Equals(cleanRoute, StringComparison.OrdinalIgnoreCase)
            || path.StartsWith(cleanRoute + "/", StringComparison.OrdinalIgnoreCase);
    }

    private void HandleAuthStateChanged()
    {
        _userMenuRows = null;
        _cachedUserId = null;
        OnMenuChanged?.Invoke();
    }

    public void Dispose()
    {
        _authService.OnAuthStateChanged -= HandleAuthStateChanged;
        _loadLock.Dispose();
    }

    /// <summary>Proyección 1:1 del resultado de los SPs de menú (snake_case de SQL Server).</summary>
    private sealed class MenuRow
    {
        public int in_menu_id { get; set; }
        public int? in_menu_padre_id { get; set; }
        public string vc_codigo { get; set; } = string.Empty;
        public string vc_titulo { get; set; } = string.Empty;
        public string vc_icono { get; set; } = "circle";
        public string? vc_ruta { get; set; }
        public short si_orden { get; set; }
    }
}
