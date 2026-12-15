namespace Shopify.Application.Services;

public sealed class AdminDashboardService(
    IAdminDashboardRepository repository,
    RefundOptions refundOptions,
    TimeProvider clock) : IAdminDashboardService
{
    public Task<AdminDashboardOverviewDto> GetOverviewAsync(CancellationToken ct) =>
        repository.GetOverviewAsync(refundOptions.Enabled, clock.GetUtcNow().UtcDateTime, ct);

    public Task<AdminOrderDetailView?> GetOrderDetailAsync(int orderId, bool canWrite, CancellationToken ct) =>
        repository.GetOrderDetailAsync(orderId, refundOptions.Enabled, canWrite, ct);

    public Task<AdminPermissionsView> GetPermissionsAsync(string actorUserId, CancellationToken ct) =>
        repository.GetPermissionsAsync(actorUserId, refundOptions.Enabled, ct);

    public Task<AdminAuditPage> GetAuditEventsAsync(int page, int pageSize, CancellationToken ct) =>
        repository.GetAuditEventsAsync(page, pageSize, ct);
}
