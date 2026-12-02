namespace AgileGatekeeper.Services.Solicitudes;

/// <summary>
/// Calcula vencimientos de SLA en horas hábiles (Lunes a Viernes, 09:00 a 18:00 hora local).
/// </summary>
public static class BusinessHoursCalculator
{
    public const int TriajeSlaBusinessHours = 9;
    private static readonly TimeSpan WorkdayStart = new(9, 0, 0);
    private static readonly TimeSpan WorkdayEnd = new(18, 0, 0);

    public static DateTime AddBusinessHoursUtc(DateTime startUtc, double businessHours, TimeZoneInfo? timeZone = null)
    {
        var tz = timeZone ?? TimeZoneInfo.Local;
        var current = TimeZoneInfo.ConvertTimeFromUtc(DateTime.SpecifyKind(startUtc, DateTimeKind.Utc), tz);
        var remainingMinutes = businessHours * 60.0;

        current = MoveToNextBusinessInstant(current);

        while (remainingMinutes > 0)
        {
            var endOfDay = current.Date + WorkdayEnd;
            var availableToday = (endOfDay - current).TotalMinutes;

            if (remainingMinutes <= availableToday)
            {
                current = current.AddMinutes(remainingMinutes);
                remainingMinutes = 0;
            }
            else
            {
                remainingMinutes -= availableToday;
                current = MoveToNextBusinessInstant(current.Date.AddDays(1) + WorkdayStart);
            }
        }

        return TimeZoneInfo.ConvertTimeToUtc(DateTime.SpecifyKind(current, DateTimeKind.Unspecified), tz);
    }

    private static DateTime MoveToNextBusinessInstant(DateTime local)
    {
        while (local.DayOfWeek is DayOfWeek.Saturday or DayOfWeek.Sunday)
        {
            local = local.Date.AddDays(1) + WorkdayStart;
        }

        if (local.TimeOfDay < WorkdayStart)
        {
            return local.Date + WorkdayStart;
        }

        if (local.TimeOfDay >= WorkdayEnd)
        {
            local = local.Date.AddDays(1) + WorkdayStart;
            while (local.DayOfWeek is DayOfWeek.Saturday or DayOfWeek.Sunday)
            {
                local = local.Date.AddDays(1) + WorkdayStart;
            }
        }

        return local;
    }
}
