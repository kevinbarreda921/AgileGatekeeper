using AgileGatekeeper.Models.Notifications;

namespace AgileGatekeeper.Services.Notifications;

public interface INotificationService
{
    Task<IReadOnlyList<UserNotificationItem>> GetCurrentUserNotificationsAsync(CancellationToken cancellationToken = default);
    Task MarkAsReadAsync(int? notificationId = null, CancellationToken cancellationToken = default);
}
