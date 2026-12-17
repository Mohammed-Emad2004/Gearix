
SET NOCOUNT ON;

-- Existing payment plans
SELECT
    Id,
    OrderId,
    PlanType,
    Status,
    TotalAmountMinor,
    InstallmentCount,
    CompletedAtUtc,
    CanceledAtUtc
FROM dbo.PaymentPlans
ORDER BY OrderId DESC;

-- Installment states
SELECT
    pp.OrderId,
    pp.Status AS PlanStatus,
    i.SequenceNumber,
    i.Kind,
    i.PlannedAmountMinor,
    i.Status AS InstallmentStatus,
    i.DueAtUtc,
    i.GraceEndsAtUtc
FROM dbo.PaymentPlans pp
JOIN dbo.PaymentPlanInstallments i
    ON i.PaymentPlanId = pp.Id
ORDER BY pp.OrderId DESC, i.SequenceNumber;

-- Orders that may be processed by expiration workers
SELECT
    Id,
    Status,
    PaymentStatus,
    ActivePaymentPlanId,
    TotalAmount,
    InventoryReservationExpiresAt
FROM dbo.Orders
WHERE InventoryReservationExpiresAt IS NOT NULL
ORDER BY InventoryReservationExpiresAt;

-- Notification outbox state
SELECT
    ProcessingStatus,
    COUNT(*) AS RecordsCount
FROM dbo.PaymentNotifications
GROUP BY ProcessingStatus;
