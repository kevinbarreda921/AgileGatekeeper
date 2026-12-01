using System.Data;
using AgileGatekeeper.Models.Security;
using AgileGatekeeper.Services.Auth;
using AgileGatekeeper.Services.Database;
using Dapper;

namespace AgileGatekeeper.Services.Security;

public sealed class RoleService : IRoleService
{
    private readonly IDbConnectionFactory _connectionFactory;
    private readonly IAuthService _authService;
    private readonly IMenuService _menuService;

    public RoleService(IDbConnectionFactory connectionFactory, IAuthService authService, IMenuService menuService)
    {
        _connectionFactory = connectionFactory;
        _authService = authService;
        _menuService = menuService;
    }

    public async Task<IReadOnlyList<RoleItem>> GetRolesAsync(CancellationToken cancellationToken = default)
    {
        using var connection = _connectionFactory.CreateConnection();
        var rows = await connection.QueryAsync<RoleRow>(new CommandDefinition(
            "security.sp_listar_roles",
            commandType: CommandType.StoredProcedure,
            cancellationToken: cancellationToken));

        return rows.Select(row => new RoleItem
        {
            Id = row.in_rol_id,
            Code = row.vc_codigo,
            Name = row.vc_nombre,
            Description = row.vc_descripcion,
            IsActive = row.bo_flag_activo,
            CreatedAt = row.dt_fecha_registro,
            UserCount = row.in_total_usuarios,
            MenuCount = row.in_total_menus
        }).ToList();
    }

    public async Task<OperationResult> SaveRoleAsync(RoleFormModel model, CancellationToken cancellationToken = default)
    {
        try
        {
            var parameters = new DynamicParameters();
            parameters.Add("@in_rol_id", model.Id, DbType.Int32);
            parameters.Add("@vc_codigo", model.Code.Trim(), DbType.AnsiString);
            parameters.Add("@vc_nombre", model.Name.Trim(), DbType.AnsiString);
            parameters.Add("@vc_descripcion", string.IsNullOrWhiteSpace(model.Description) ? null : model.Description.Trim(), DbType.AnsiString);
            parameters.Add("@bo_flag_activo", model.IsActive, DbType.Boolean);
            parameters.Add("@vc_usuario", _authService.CurrentUser.Email, DbType.AnsiString);

            using var connection = _connectionFactory.CreateConnection();
            var roleId = await connection.ExecuteScalarAsync<int>(new CommandDefinition(
                "security.sp_guardar_rol",
                parameters,
                commandType: CommandType.StoredProcedure,
                cancellationToken: cancellationToken));

            // Activar / desactivar un rol puede alterar el menú del usuario actual
            _menuService.InvalidateCache();
            return OperationResult.Ok(roleId);
        }
        catch (Exception ex)
        {
            return OperationResult.Fail(SqlErrorTranslator.Translate(ex, "No se pudo guardar el rol."));
        }
    }

    public async Task<IReadOnlyList<UserRoleSummary>> GetUsersWithRolesAsync(CancellationToken cancellationToken = default)
    {
        using var connection = _connectionFactory.CreateConnection();
        var rows = await connection.QueryAsync<UserRoleRow>(new CommandDefinition(
            "security.sp_listar_usuarios_roles",
            commandType: CommandType.StoredProcedure,
            cancellationToken: cancellationToken));

        return rows.Select(row => new UserRoleSummary
        {
            UserId = row.in_usuario_id,
            FullName = $"{row.vc_nombre} {row.vc_apellido}".Trim(),
            Email = row.vc_correo,
            AvatarUrl = row.vc_avatar_url,
            IsActive = row.bo_flag_activo,
            LastLogin = row.dt_fecha_ultimo_login,
            Roles = row.vc_roles
        }).ToList();
    }

    public async Task<IReadOnlyCollection<int>> GetRoleIdsByUserAsync(int userId, CancellationToken cancellationToken = default)
    {
        using var connection = _connectionFactory.CreateConnection();
        var ids = await connection.QueryAsync<int>(new CommandDefinition(
            "security.sp_listar_roles_por_usuario",
            new { in_usuario_id = userId },
            commandType: CommandType.StoredProcedure,
            cancellationToken: cancellationToken));

        return ids.ToHashSet();
    }

    public async Task<OperationResult> SaveUserRolesAsync(int userId, IEnumerable<int> roleIds, CancellationToken cancellationToken = default)
    {
        try
        {
            var parameters = new DynamicParameters();
            parameters.Add("@in_usuario_id", userId, DbType.Int32);
            parameters.Add("@vc_rol_ids", string.Join(',', roleIds.Distinct()), DbType.AnsiString);
            parameters.Add("@vc_usuario", _authService.CurrentUser.Email, DbType.AnsiString);

            using var connection = _connectionFactory.CreateConnection();
            await connection.ExecuteAsync(new CommandDefinition(
                "security.sp_guardar_usuario_rol",
                parameters,
                commandType: CommandType.StoredProcedure,
                cancellationToken: cancellationToken));

            if (userId == _authService.CurrentUser.Id)
            {
                _menuService.InvalidateCache();
            }

            return OperationResult.Ok(userId);
        }
        catch (Exception ex)
        {
            return OperationResult.Fail(SqlErrorTranslator.Translate(ex, "No se pudieron guardar los roles del usuario."));
        }
    }

    private sealed class RoleRow
    {
        public int in_rol_id { get; set; }
        public string vc_codigo { get; set; } = string.Empty;
        public string vc_nombre { get; set; } = string.Empty;
        public string? vc_descripcion { get; set; }
        public bool bo_flag_activo { get; set; }
        public DateTime dt_fecha_registro { get; set; }
        public int in_total_usuarios { get; set; }
        public int in_total_menus { get; set; }
    }

    private sealed class UserRoleRow
    {
        public int in_usuario_id { get; set; }
        public string vc_nombre { get; set; } = string.Empty;
        public string vc_apellido { get; set; } = string.Empty;
        public string vc_correo { get; set; } = string.Empty;
        public string? vc_avatar_url { get; set; }
        public bool bo_flag_activo { get; set; }
        public DateTime? dt_fecha_ultimo_login { get; set; }
        public string vc_roles { get; set; } = string.Empty;
    }
}
