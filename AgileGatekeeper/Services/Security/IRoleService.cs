using AgileGatekeeper.Models.Security;

namespace AgileGatekeeper.Services.Security;

/// <summary>Administración de roles y su asignación a usuarios.</summary>
public interface IRoleService
{
    Task<IReadOnlyList<RoleItem>> GetRolesAsync(CancellationToken cancellationToken = default);

    Task<OperationResult> SaveRoleAsync(RoleFormModel model, CancellationToken cancellationToken = default);

    Task<IReadOnlyList<UserRoleSummary>> GetUsersWithRolesAsync(CancellationToken cancellationToken = default);

    Task<IReadOnlyCollection<int>> GetRoleIdsByUserAsync(int userId, CancellationToken cancellationToken = default);

    Task<OperationResult> SaveUserRolesAsync(int userId, IEnumerable<int> roleIds, CancellationToken cancellationToken = default);
}
