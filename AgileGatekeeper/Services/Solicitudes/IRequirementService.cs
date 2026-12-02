using AgileGatekeeper.Models.Security;
using AgileGatekeeper.Models.Solicitudes;

namespace AgileGatekeeper.Services.Solicitudes;

public interface IRequirementService
{
    Task<IReadOnlyList<RequirementStatusItem>> GetStatusesAsync(CancellationToken cancellationToken = default);
    Task<IReadOnlyList<RequirementSummary>> GetRequirementsAsync(bool viewAll, CancellationToken cancellationToken = default);
    Task<(OperationResult Result, string? CorrelativeCode)> CreateRequirementAsync(CreateRequirementModel model, CancellationToken cancellationToken = default);
    Task<RequirementFullDetail?> OpenRequirementDetailAsync(int requirementId, bool isProductOwner, CancellationToken cancellationToken = default);
    Task<OperationResult> ResolveRequirementAsync(int requirementId, bool approve, string? observation, CancellationToken cancellationToken = default);
    Task<OperationResult> UpdateDetailStatusAsync(int detailId, int statusId, CancellationToken cancellationToken = default);
}
