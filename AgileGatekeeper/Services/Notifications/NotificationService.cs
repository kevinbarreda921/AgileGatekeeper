using System.Data;
using AgileGatekeeper.Models.Notifications;
using AgileGatekeeper.Services.Auth;
using AgileGatekeeper.Services.Database;
using Dapper;

namespace AgileGatekeeper.Services.Notifications;

public sealed class NotificationService : INotificationService
{
    private readonly IDbConnectionFactory _connectionFactory;
    private readonly IAuthService _authService;

    public NotificationService(IDbConnectionFactory connectionFactory, IAuthService authService)
    {
        _connectionFactory = connectionFactory;
        _authService = authService;
    }

    public async Task<IReadOnlyList<UserNotificationItem>> GetCurrentUserNotificationsAsync(CancellationToken cancellationToken = default)
    {
        if (!_authService.IsAuthenticated)
        {
            return Array.Empty<UserNotificationItem>();
        }

        using var connection = _connectionFactory.CreateConnection();
        var rows = await connection.QueryAsync<NotificationRow>(new CommandDefinition(
            "notification.sp_listar_notificaciones_usuario",
            new { in_usuario_id = _authService.CurrentUser.Id },
            commandType: CommandType.StoredProcedure,
            cancellationToken: cancellationToken));

        var list = rows.Select(r => new UserNotificationItem
        {
            Id = r.in_notificacion_id,
            UserId = r.in_usuario_id,
            RequirementId = r.in_requerimiento_id,
            Type = r.vc_tipo,
            Title = r.vc_titulo,
            Message = r.nv_mensaje,
            IsRead = r.bo_flag_leido,
            CreatedAtUtc = DateTime.SpecifyKind(r.dt_fecha_registro, DateTimeKind.Utc)
        }).ToList();

        _authService.CurrentUser.UnreadNotificationsCount = list.Count(n => !n.IsRead);
        return list;
    }

    public async Task MarkAsReadAsync(int? notificationId = null, CancellationToken cancellationToken = default)
    {
        if (!_authService.IsAuthenticated)
        {
            return;
        }

        using var connection = _connectionFactory.CreateConnection();
        var parameters = new DynamicParameters();
        parameters.Add("@in_notificacion_id", notificationId, DbType.Int32);
        parameters.Add("@in_usuario_id", _authService.CurrentUser.Id, DbType.Int32);
        parameters.Add("@vc_usuario", _authService.CurrentUser.Email, DbType.AnsiString);

        await connection.ExecuteAsync(new CommandDefinition(
            "notification.sp_marcar_notificacion_leida",
            parameters,
            commandType: CommandType.StoredProcedure,
            cancellationToken: cancellationToken));
    }

    private sealed class NotificationRow
    {
        public int in_notificacion_id { get; set; }
        public int in_usuario_id { get; set; }
        public int? in_requerimiento_id { get; set; }
        public string vc_tipo { get; set; } = string.Empty;
        public string vc_titulo { get; set; } = string.Empty;
        public string nv_mensaje { get; set; } = string.Empty;
        public bool bo_flag_leido { get; set; }
        public DateTime dt_fecha_registro { get; set; }
    }
}
