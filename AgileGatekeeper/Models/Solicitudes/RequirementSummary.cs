namespace AgileGatekeeper.Models.Solicitudes;

public enum SlaVisualState
{
    /// <summary>SLA detenido porque el PO ya aprobó o rechazó.</summary>
    Stopped,
    /// <summary>Dentro del tiempo de SLA (más de 1 hora restante).</summary>
    OnTrack,
    /// <summary>Falta 1 hora o menos para el vencimiento (1ra alerta).</summary>
    Warning,
    /// <summary>Superó las 9 horas hábiles sin aprobación ni rechazo (infracción).</summary>
    Breached
}

/// <summary>Resumen de requerimiento para listado / dashboard de triaje.</summary>
public class RequirementSummary
{
    public int Id { get; init; }
    public string CorrelativeCode { get; init; } = string.Empty;
    public string Title { get; init; } = string.Empty;
    public int RequesterId { get; init; }
    public string RequesterName { get; init; } = string.Empty;
    public string RequesterEmail { get; init; } = string.Empty;
    public int? ProductOwnerId { get; init; }
    public string? ProductOwnerName { get; init; }

    public int StatusId { get; init; }
    public string StatusCode { get; init; } = string.Empty;
    public string StatusName { get; init; } = string.Empty;
    public string? StatusDescription { get; init; }
    public string StatusColor { get; init; } = "slate";
    public string? PoObservation { get; init; }

    public DateTime SentAtUtc { get; init; }
    public DateTime? PoOpenedAtUtc { get; init; }
    public DateTime SlaDeadlineUtc { get; init; }
    public DateTime? SlaClosedAtUtc { get; init; }
    public bool WarningAlertSent { get; init; }
    public bool SlaBreachedFlag { get; init; }
    public int DetailCount { get; init; }

    public bool IsClosed => SlaClosedAtUtc.HasValue;

    public SlaVisualState GetSlaState(DateTime? utcNow = null)
    {
        if (IsClosed)
        {
            return SlaVisualState.Stopped;
        }

        var now = utcNow ?? DateTime.UtcNow;
        if (SlaBreachedFlag || now >= SlaDeadlineUtc)
        {
            return SlaVisualState.Breached;
        }

        if (WarningAlertSent || now >= SlaDeadlineUtc.AddHours(-1))
        {
            return SlaVisualState.Warning;
        }

        return SlaVisualState.OnTrack;
    }

    public string GetSlaStatusLabel(DateTime? utcNow = null)
    {
        var now = utcNow ?? DateTime.UtcNow;
        var state = GetSlaState(now);

        if (state == SlaVisualState.Stopped)
        {
            return SlaBreachedFlag ? "Cerrado (fuera de SLA)" : "SLA cumplido";
        }

        if (state == SlaVisualState.Breached)
        {
            var overdue = now - SlaDeadlineUtc;
            return overdue.TotalHours >= 1
                ? $"Infracción SLA (+{(int)overdue.TotalHours}h {overdue.Minutes}m)"
                : $"Infracción SLA (+{Math.Max(1, overdue.Minutes)}m)";
        }

        var remaining = SlaDeadlineUtc - now;
        if (state == SlaVisualState.Warning)
        {
            return $"Por vencer ({Math.Max(1, (int)remaining.TotalMinutes)}m)";
        }

        return remaining.TotalHours >= 1
            ? $"En tiempo ({(int)remaining.TotalHours}h {remaining.Minutes}m)"
            : $"En tiempo ({remaining.Minutes}m)";
    }
}
