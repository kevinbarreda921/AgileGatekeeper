using System.Data;
using AgileGatekeeper.Services.Database;
using Dapper;

namespace AgileGatekeeper.Services.Solicitudes;

/// <summary>
/// Servicio en segundo plano que supervisa el SLA de Triaje (9 horas hábiles) cada minuto:
/// - 1 hora antes del vencimiento: dispara recordatorio (SLA_ADVERTENCIA).
/// - Al vencer las 9 horas hábiles: dispara 2da notificación marcando infracción (SLA_INFRACCION).
/// </summary>
public sealed class SlaMonitorHostedService : BackgroundService
{
    private static readonly TimeSpan EvaluationInterval = TimeSpan.FromMinutes(1);
    private readonly IDbConnectionFactory _connectionFactory;
    private readonly ILogger<SlaMonitorHostedService> _logger;

    public SlaMonitorHostedService(IDbConnectionFactory connectionFactory, ILogger<SlaMonitorHostedService> logger)
    {
        _connectionFactory = connectionFactory;
        _logger = logger;
    }

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        using var timer = new PeriodicTimer(EvaluationInterval);

        while (!stoppingToken.IsCancellationRequested)
        {
            try
            {
                using var connection = _connectionFactory.CreateConnection();
                var alerts = await connection.QueryAsync<SlaAlertRow>(new CommandDefinition(
                    "backlog.sp_evaluar_alertas_sla",
                    new { dt_ahora = DateTime.UtcNow },
                    commandType: CommandType.StoredProcedure,
                    cancellationToken: stoppingToken));

                foreach (var alert in alerts)
                {
                    _logger.LogWarning(
                        "[SLA Triaje] {Tipo} disparada para {Codigo} (\"{Titulo}\"). Límite UTC: {Limite:u}",
                        alert.vc_tipo,
                        alert.vc_codigo_correlativo,
                        alert.vc_titulo,
                        alert.dt_fecha_limite_sla);
                }
            }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested)
            {
                break;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al evaluar alertas de SLA de triaje.");
            }

            try
            {
                await timer.WaitForNextTickAsync(stoppingToken);
            }
            catch (OperationCanceledException)
            {
                break;
            }
        }
    }

    private sealed class SlaAlertRow
    {
        public int in_requerimiento_id { get; set; }
        public string vc_codigo_correlativo { get; set; } = string.Empty;
        public string vc_titulo { get; set; } = string.Empty;
        public string vc_tipo { get; set; } = string.Empty;
        public DateTime dt_fecha_limite_sla { get; set; }
    }
}
