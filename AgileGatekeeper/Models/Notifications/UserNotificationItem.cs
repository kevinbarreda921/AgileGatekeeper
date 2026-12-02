namespace AgileGatekeeper.Models.Notifications;

public sealed class UserNotificationItem
{
    public int Id { get; init; }
    public int UserId { get; init; }
    public int? RequirementId { get; init; }
    public string Type { get; init; } = string.Empty;
    public string Title { get; init; } = string.Empty;
    public string Message { get; init; } = string.Empty;
    public bool IsRead { get; set; }
    public DateTime CreatedAtUtc { get; init; }
}
