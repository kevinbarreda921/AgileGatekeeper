using System.Data;
using System.Text.Json;
using AgileGatekeeper.Models.Security;
using AgileGatekeeper.Models.Solicitudes;
using AgileGatekeeper.Services.Auth;
using AgileGatekeeper.Services.Database;
using Dapper;

namespace AgileGatekeeper.Services.Solicitudes;

public sealed class RequirementService : IRequirementService
{
    private readonly IDbConnectionFactory _connectionFactory;
    private readonly IAuthService _authService;

    public RequirementService(IDbConnectionFactory connectionFactory, IAuthService authService)
    {
        _connectionFactory = connectionFactory;
        _authService = authService;
    }

    public async Task<IReadOnlyList<RequirementStatusItem>> GetStatusesAsync(CancellationToken cancellationToken = default)
    {
        using var connection = _connectionFactory.CreateConnection();
        var rows = await connection.QueryAsync<StatusRow>(new CommandDefinition(
            "backlog.sp_listar_estados_requerimiento",
            commandType: CommandType.StoredProcedure,
            cancellationToken: cancellationToken));

        return rows.Select(r => new RequirementStatusItem
        {
            Id = r.in_estado_requerimiento_id,
            Code = r.vc_codigo,
            Name = r.vc_nombre,
            Description = r.vc_descripcion,
            Color = r.vc_color,
            Order = r.si_orden
        }).ToList();
    }

    public async Task<IReadOnlyList<RequirementSummary>> GetRequirementsAsync(bool viewAll, CancellationToken cancellationToken = default)
    {
        using var connection = _connectionFactory.CreateConnection();

        // Sincronizar alertas SLA antes de renderizar el tablero
        await connection.ExecuteAsync(new CommandDefinition(
            "backlog.sp_evaluar_alertas_sla",
            new { dt_ahora = DateTime.UtcNow },
            commandType: CommandType.StoredProcedure,
            cancellationToken: cancellationToken));

        var parameters = new DynamicParameters();
        parameters.Add("@in_usuario_id", _authService.CurrentUser.Id, DbType.Int32);
        parameters.Add("@bo_ver_todos", viewAll, DbType.Boolean);

        var rows = await connection.QueryAsync<RequirementRow>(new CommandDefinition(
            "backlog.sp_listar_requerimientos",
            parameters,
            commandType: CommandType.StoredProcedure,
            cancellationToken: cancellationToken));

        return rows.Select(MapSummary).ToList();
    }

    public async Task<(OperationResult Result, string? CorrelativeCode)> CreateRequirementAsync(
        CreateRequirementModel model,
        CancellationToken cancellationToken = default)
    {
        var validDetails = model.Details
            .Select(d => d.Description?.Trim())
            .Where(d => !string.IsNullOrWhiteSpace(d))
            .Cast<string>()
            .ToList();

        if (validDetails.Count == 0)
        {
            return (OperationResult.Fail("Debe agregar al menos un detalle para el requerimiento."), null);
        }

        try
        {
            var sentAtUtc = DateTime.UtcNow;
            var slaDeadlineUtc = BusinessHoursCalculator.AddBusinessHoursUtc(sentAtUtc, BusinessHoursCalculator.TriajeSlaBusinessHours);
            var detailsJson = JsonSerializer.Serialize(validDetails);

            var parameters = new DynamicParameters();
            parameters.Add("@in_solicitante_id", _authService.CurrentUser.Id, DbType.Int32);
            parameters.Add("@vc_titulo", model.Title.Trim(), DbType.AnsiString);
            parameters.Add("@nv_detalles_json", detailsJson, DbType.String);
            parameters.Add("@dt_fecha_envio", sentAtUtc, DbType.DateTime2);
            parameters.Add("@dt_fecha_limite_sla", slaDeadlineUtc, DbType.DateTime2);
            parameters.Add("@vc_usuario", _authService.CurrentUser.Email, DbType.AnsiString);

            using var connection = _connectionFactory.CreateConnection();
            var created = await connection.QueryFirstAsync<CreatedRequirementRow>(new CommandDefinition(
                "backlog.sp_crear_requerimiento",
                parameters,
                commandType: CommandType.StoredProcedure,
                cancellationToken: cancellationToken));

            return (OperationResult.Ok(created.in_requerimiento_id), created.vc_codigo_correlativo);
        }
        catch (Exception ex)
        {
            return (OperationResult.Fail(SqlErrorTranslator.Translate(ex, "No se pudo registrar la solicitud.")), null);
        }
    }

    public async Task<RequirementFullDetail?> OpenRequirementDetailAsync(
        int requirementId,
        bool isProductOwner,
        CancellationToken cancellationToken = default)
    {
        using var connection = _connectionFactory.CreateConnection();
        var parameters = new DynamicParameters();
        parameters.Add("@in_requerimiento_id", requirementId, DbType.Int32);
        parameters.Add("@in_usuario_id", _authService.CurrentUser.Id, DbType.Int32);
        parameters.Add("@bo_es_po", isProductOwner, DbType.Boolean);
        parameters.Add("@vc_usuario", _authService.CurrentUser.Email, DbType.AnsiString);

        using var multi = await connection.QueryMultipleAsync(new CommandDefinition(
            "backlog.sp_obtener_requerimiento_detalle",
            parameters,
            commandType: CommandType.StoredProcedure,
            cancellationToken: cancellationToken));

        var headerRow = await multi.ReadFirstOrDefaultAsync<RequirementRow>();
        if (headerRow is null)
        {
            return null;
        }

        var detailRows = await multi.ReadAsync<DetailRow>();

        return new RequirementFullDetail
        {
            Header = MapSummary(headerRow),
            Details = detailRows.Select(d => new RequirementDetailItem
            {
                Id = d.in_requerimiento_detalle_id,
                RequirementId = d.in_requerimiento_id,
                Order = d.si_orden,
                Description = d.nv_descripcion,
                StatusId = d.in_estado_requerimiento_id,
                StatusCode = d.vc_estado_codigo,
                StatusName = d.vc_estado_nombre,
                StatusColor = d.vc_estado_color
            }).ToList()
        };
    }

    public async Task<OperationResult> ResolveRequirementAsync(
        int requirementId,
        bool approve,
        string? observation,
        CancellationToken cancellationToken = default)
    {
        try
        {
            var parameters = new DynamicParameters();
            parameters.Add("@in_requerimiento_id", requirementId, DbType.Int32);
            parameters.Add("@vc_codigo_estado", approve ? "LISTO_DESARROLLO" : "RECHAZADO", DbType.AnsiString);
            parameters.Add("@vc_observacion_po", observation, DbType.AnsiString);
            parameters.Add("@in_usuario_id", _authService.CurrentUser.Id, DbType.Int32);
            parameters.Add("@vc_usuario", _authService.CurrentUser.Email, DbType.AnsiString);

            using var connection = _connectionFactory.CreateConnection();
            await connection.ExecuteAsync(new CommandDefinition(
                "backlog.sp_resolver_requerimiento",
                parameters,
                commandType: CommandType.StoredProcedure,
                cancellationToken: cancellationToken));

            return OperationResult.Ok(requirementId);
        }
        catch (Exception ex)
        {
            return OperationResult.Fail(SqlErrorTranslator.Translate(ex, "No se pudo resolver el requerimiento."));
        }
    }

    public async Task<OperationResult> UpdateDetailStatusAsync(int detailId, int statusId, CancellationToken cancellationToken = default)
    {
        try
        {
            var parameters = new DynamicParameters();
            parameters.Add("@in_requerimiento_detalle_id", detailId, DbType.Int32);
            parameters.Add("@in_estado_requerimiento_id", statusId, DbType.Int32);
            parameters.Add("@vc_usuario", _authService.CurrentUser.Email, DbType.AnsiString);

            using var connection = _connectionFactory.CreateConnection();
            await connection.ExecuteAsync(new CommandDefinition(
                "backlog.sp_actualizar_estado_detalle",
                parameters,
                commandType: CommandType.StoredProcedure,
                cancellationToken: cancellationToken));

            return OperationResult.Ok(detailId);
        }
        catch (Exception ex)
        {
            return OperationResult.Fail(SqlErrorTranslator.Translate(ex, "No se pudo actualizar el estado del detalle."));
        }
    }

    private static RequirementSummary MapSummary(RequirementRow r) => new()
    {
        Id = r.in_requerimiento_id,
        CorrelativeCode = r.vc_codigo_correlativo,
        Title = r.vc_titulo,
        RequesterId = r.in_solicitante_id,
        RequesterName = r.vc_solicitante_nombre,
        RequesterEmail = r.vc_solicitante_correo,
        ProductOwnerId = r.in_product_owner_id,
        ProductOwnerName = r.vc_po_nombre,
        StatusId = r.in_estado_requerimiento_id,
        StatusCode = r.vc_estado_codigo,
        StatusName = r.vc_estado_nombre,
        StatusDescription = r.vc_estado_descripcion,
        StatusColor = r.vc_estado_color,
        PoObservation = r.vc_observacion_po,
        SentAtUtc = DateTime.SpecifyKind(r.dt_fecha_envio, DateTimeKind.Utc),
        PoOpenedAtUtc = r.dt_fecha_apertura_po.HasValue ? DateTime.SpecifyKind(r.dt_fecha_apertura_po.Value, DateTimeKind.Utc) : null,
        SlaDeadlineUtc = DateTime.SpecifyKind(r.dt_fecha_limite_sla, DateTimeKind.Utc),
        SlaClosedAtUtc = r.dt_fecha_cierre_sla.HasValue ? DateTime.SpecifyKind(r.dt_fecha_cierre_sla.Value, DateTimeKind.Utc) : null,
        WarningAlertSent = r.bo_flag_alerta_previa_enviada,
        SlaBreachedFlag = r.bo_flag_infraccion_sla,
        DetailCount = r.in_total_detalles
    };

    private sealed class StatusRow
    {
        public int in_estado_requerimiento_id { get; set; }
        public string vc_codigo { get; set; } = string.Empty;
        public string vc_nombre { get; set; } = string.Empty;
        public string? vc_descripcion { get; set; }
        public string vc_color { get; set; } = "slate";
        public short si_orden { get; set; }
    }

    private sealed class CreatedRequirementRow
    {
        public int in_requerimiento_id { get; set; }
        public string vc_codigo_correlativo { get; set; } = string.Empty;
    }

    private sealed class RequirementRow
    {
        public int in_requerimiento_id { get; set; }
        public string vc_codigo_correlativo { get; set; } = string.Empty;
        public string vc_titulo { get; set; } = string.Empty;
        public int in_solicitante_id { get; set; }
        public string vc_solicitante_nombre { get; set; } = string.Empty;
        public string vc_solicitante_correo { get; set; } = string.Empty;
        public int? in_product_owner_id { get; set; }
        public string? vc_po_nombre { get; set; }
        public int in_estado_requerimiento_id { get; set; }
        public string vc_estado_codigo { get; set; } = string.Empty;
        public string vc_estado_nombre { get; set; } = string.Empty;
        public string? vc_estado_descripcion { get; set; }
        public string vc_estado_color { get; set; } = "slate";
        public string? vc_observacion_po { get; set; }
        public DateTime dt_fecha_envio { get; set; }
        public DateTime? dt_fecha_apertura_po { get; set; }
        public DateTime dt_fecha_limite_sla { get; set; }
        public DateTime? dt_fecha_cierre_sla { get; set; }
        public bool bo_flag_alerta_previa_enviada { get; set; }
        public bool bo_flag_infraccion_sla { get; set; }
        public int in_total_detalles { get; set; }
    }

    private sealed class DetailRow
    {
        public int in_requerimiento_detalle_id { get; set; }
        public int in_requerimiento_id { get; set; }
        public short si_orden { get; set; }
        public string nv_descripcion { get; set; } = string.Empty;
        public int in_estado_requerimiento_id { get; set; }
        public string vc_estado_codigo { get; set; } = string.Empty;
        public string vc_estado_nombre { get; set; } = string.Empty;
        public string vc_estado_color { get; set; } = "slate";
    }
}
