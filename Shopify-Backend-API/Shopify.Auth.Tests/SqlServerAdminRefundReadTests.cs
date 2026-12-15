using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Shopify.Api.Controllers;
using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Identity;
using Shopify.Infrastructure.Services;
using Xunit;

namespace Shopify.Auth.Tests;

[Collection("Gearix SQL Server integration")]
public sealed class SqlServerAdminRefundReadTests
{
    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task AdminOrdersFiltersPaginationOrderingAndDeduplicationWorkOnSqlServer()
    {
        await using var fixture = await AdminReadFixture.CreateAsync();
        var t0 = SqlTestDatabase.Now;

        // 1. Paid + no refunds (must never be dropped when unfiltered)
        var paidNoRefund = await fixture.CreateOrderAsync(
            t0.AddMinutes(1), OrderStatuses.Delivered, PaymentStatuses.Paid, 120m, 12000);

        // 2. Paid + Reserved (grouped under Pending filter)
        var paidReserved = await fixture.CreateOrderAsync(
            t0.AddMinutes(2), OrderStatuses.Confirmed, PaymentStatuses.Paid, 150m, 15000);
        await fixture.AddRefundRequestAsync(paidReserved, 3000, RefundRequestStatuses.Reserved, t0.AddMinutes(3));

        // 3. Paid + Cancelled fulfillment + multiple requests (Succeeded older, Dispatching newer -> no duplicate order!)
        var paidDispatching = await fixture.CreateOrderAsync(
            t0.AddMinutes(3), OrderStatuses.Cancelled, PaymentStatuses.Paid, 200m, 20000);
        await fixture.AddRefundRequestAsync(paidDispatching, 2000, RefundRequestStatuses.Succeeded, t0.AddMinutes(4),
            withRefundTx: true);
        await fixture.AddRefundRequestAsync(paidDispatching, 2000, RefundRequestStatuses.Dispatching, t0.AddMinutes(5));

        // 4. PartiallyRefunded + Pending
        var partialPending = await fixture.CreateOrderAsync(
            t0.AddMinutes(4), OrderStatuses.Shipped, PaymentStatuses.PartiallyRefunded, 250m, 25000);
        await fixture.AddRefundRequestAsync(partialPending, 5000, RefundRequestStatuses.Pending, t0.AddMinutes(6),
            providerRef: "re_pending_" + fixture.Token);

        // 5. PartiallyRefunded + Unknown + Failed + multiple external LedgerRecorded rows (Unknown wins)
        var partialUnknown = await fixture.CreateOrderAsync(
            t0.AddMinutes(5), OrderStatuses.Processing, PaymentStatuses.PartiallyRefunded, 300m, 30000);
        await fixture.AddRefundRequestAsync(partialUnknown, 4000, RefundRequestStatuses.Failed, t0.AddMinutes(7));
        await fixture.AddRefundRequestAsync(partialUnknown, 4000, RefundRequestStatuses.Unknown, t0.AddMinutes(8));
        await fixture.AddExternalRefundAsync(partialUnknown, 1000, "succeeded", false, "LedgerRecorded", createLinkedTx: true);
        await fixture.AddExternalRefundAsync(partialUnknown, 1000, "succeeded", false, "LedgerRecorded", createLinkedTx: true);

        // 6. Refunded + Succeeded
        var refundedSucceeded = await fixture.CreateOrderAsync(
            t0.AddMinutes(6), OrderStatuses.Delivered, PaymentStatuses.Refunded, 100m, 10000);
        await fixture.AddRefundRequestAsync(refundedSucceeded, 10000, RefundRequestStatuses.Succeeded, t0.AddMinutes(9),
            withRefundTx: true);

        // 7. RequiresReview + Failed request + NeedsReview external refund (NeedsReview wins, same timestamp tie-break on Id)
        var reviewSameTimeA = await fixture.CreateOrderAsync(
            t0.AddMinutes(7), OrderStatuses.Delivered, PaymentStatuses.RequiresReview, 400m, 40000);
        await fixture.AddRefundRequestAsync(reviewSameTimeA, 5000, RefundRequestStatuses.Failed, t0.AddMinutes(10));
        await fixture.AddExternalRefundAsync(reviewSameTimeA, 5000, "succeeded", true, "NeedsReview");

        // 8. Paid + Request in NeedsReview (also same timestamp t0+7m to test OrderDate DESC, Id DESC tie-breaking)
        var paidRequestNeedsReviewB = await fixture.CreateOrderAsync(
            t0.AddMinutes(7), OrderStatuses.Confirmed, PaymentStatuses.Paid, 500m, 50000);
        await fixture.AddRefundRequestAsync(paidRequestNeedsReviewB, 5000, RefundRequestStatuses.NeedsReview, t0.AddMinutes(11));

        await using var db = await SqlTestDatabase.OpenAsync();
        var repo = new RefundRepository(db);

        // All orders + ordering (OrderDate DESC, Id DESC) + no duplicates
        var allPage = await repo.GetAdminOrdersAsync(1, 25, null, null, CancellationToken.None);
        Assert.Equal(8, allPage.TotalCount);
        Assert.Equal(8, allPage.Items.Count);
        Assert.Equal(
            [paidRequestNeedsReviewB.OrderId, reviewSameTimeA.OrderId, refundedSucceeded.OrderId,
             partialUnknown.OrderId, partialPending.OrderId, paidDispatching.OrderId, paidReserved.OrderId, paidNoRefund.OrderId],
            allPage.Items.Select(x => x.OrderId).ToArray());

        // Distinct FulfillmentStatus vs PaymentStatus + projected RefundStatus values (including null, Succeeded, NeedsReview)
        var byId = allPage.Items.ToDictionary(x => x.OrderId);
        Assert.Null(byId[paidNoRefund.OrderId].RefundStatus);
        Assert.Equal(OrderStatuses.Cancelled, byId[paidDispatching.OrderId].FulfillmentStatus);
        Assert.Equal(PaymentStatuses.Paid, byId[paidDispatching.OrderId].PaymentStatus);
        Assert.Equal("Pending", byId[paidReserved.OrderId].RefundStatus);
        Assert.Equal("Pending", byId[paidDispatching.OrderId].RefundStatus);
        Assert.Equal("Pending", byId[partialPending.OrderId].RefundStatus);
        Assert.Equal("Unknown", byId[partialUnknown.OrderId].RefundStatus);
        Assert.Equal("Succeeded", byId[refundedSucceeded.OrderId].RefundStatus);
        Assert.Equal("NeedsReview", byId[reviewSameTimeA.OrderId].RefundStatus);
        Assert.Equal("NeedsReview", byId[paidRequestNeedsReviewB.OrderId].RefundStatus);

        // PaymentStatus filters
        Assert.Equal(4, (await repo.GetAdminOrdersAsync(1, 25, "Paid", "All", CancellationToken.None)).TotalCount);
        var partialOnly = await repo.GetAdminOrdersAsync(1, 25, "PartiallyRefunded", null, CancellationToken.None);
        Assert.Equal([partialUnknown.OrderId, partialPending.OrderId], partialOnly.Items.Select(x => x.OrderId).ToArray());
        var refundedOnly = await repo.GetAdminOrdersAsync(1, 25, "Refunded", "All", CancellationToken.None);
        Assert.Equal([refundedSucceeded.OrderId], refundedOnly.Items.Select(x => x.OrderId).ToArray());
        var reviewPayOnly = await repo.GetAdminOrdersAsync(1, 25, "RequiresReview", "All", CancellationToken.None);
        Assert.Equal([reviewSameTimeA.OrderId], reviewPayOnly.Items.Select(x => x.OrderId).ToArray());

        // RefundStatus filters: Pending (covers Reserved, Dispatching, Pending), Unknown, NeedsReview (request + external)
        var pendingOnly = await repo.GetAdminOrdersAsync(1, 25, "All", "Pending", CancellationToken.None);
        Assert.Equal([partialPending.OrderId, paidDispatching.OrderId, paidReserved.OrderId],
            pendingOnly.Items.Select(x => x.OrderId).ToArray());

        var unknownOnly = await repo.GetAdminOrdersAsync(1, 25, "All", "Unknown", CancellationToken.None);
        Assert.Equal([partialUnknown.OrderId], unknownOnly.Items.Select(x => x.OrderId).ToArray());

        var needsReviewOnly = await repo.GetAdminOrdersAsync(1, 25, "All", "NeedsReview", CancellationToken.None);
        Assert.Equal([paidRequestNeedsReviewB.OrderId, reviewSameTimeA.OrderId],
            needsReviewOnly.Items.Select(x => x.OrderId).ToArray());

        // Combined PaymentStatus + RefundStatus
        var combined = await repo.GetAdminOrdersAsync(1, 25, "PartiallyRefunded", "Pending", CancellationToken.None);
        Assert.Equal([partialPending.OrderId], combined.Items.Select(x => x.OrderId).ToArray());

        var combinedReview = await repo.GetAdminOrdersAsync(1, 25, "Paid", "NeedsReview", CancellationToken.None);
        Assert.Equal([paidRequestNeedsReviewB.OrderId], combinedReview.Items.Select(x => x.OrderId).ToArray());

        // Pagination + TotalCount
        var p1 = await repo.GetAdminOrdersAsync(1, 3, "All", "All", CancellationToken.None);
        var p2 = await repo.GetAdminOrdersAsync(2, 3, "All", "All", CancellationToken.None);
        var p3 = await repo.GetAdminOrdersAsync(3, 3, "All", "All", CancellationToken.None);
        Assert.Equal(8, p1.TotalCount);
        Assert.Equal(8, p2.TotalCount);
        Assert.Equal(8, p3.TotalCount);
        Assert.Equal(3, p1.Items.Count);
        Assert.Equal(3, p2.Items.Count);
        Assert.Equal(2, p3.Items.Count);
        Assert.Equal(allPage.Items.Select(x => x.OrderId),
            p1.Items.Concat(p2.Items).Concat(p3.Items).Select(x => x.OrderId));

        // Newly expanded individual status filters also work on SQL Server, while invalid strings throw ArgumentException
        Assert.Equal(2, (await repo.GetAdminOrdersAsync(1, 25, "All", "Succeeded", CancellationToken.None)).TotalCount);
        Assert.Equal(2, (await repo.GetAdminOrdersAsync(1, 25, "All", "Failed", CancellationToken.None)).TotalCount);
        Assert.Single((await repo.GetAdminOrdersAsync(1, 25, "All", "Reserved", CancellationToken.None)).Items);
        Assert.Single((await repo.GetAdminOrdersAsync(1, 25, "All", "Dispatching", CancellationToken.None)).Items);
        await Assert.ThrowsAsync<ArgumentException>(() =>
            repo.GetAdminOrdersAsync(1, 25, "All", "bogus", CancellationToken.None));

        // Server-side filters: OrderId, Customer, DateFrom/DateTo, FulfillmentStatus, PaymentProvider
        var byOrderId = await repo.GetAdminOrdersAsync(
            new AdminOrdersQuery(1, 25, OrderId: partialPending.OrderId), CancellationToken.None);
        Assert.Equal([partialPending.OrderId], byOrderId.Items.Select(x => x.OrderId).ToArray());

        var byFulfillment = await repo.GetAdminOrdersAsync(
            new AdminOrdersQuery(1, 25, FulfillmentStatus: OrderStatuses.Cancelled), CancellationToken.None);
        Assert.Equal([paidDispatching.OrderId], byFulfillment.Items.Select(x => x.OrderId).ToArray());

        var byProvider = await repo.GetAdminOrdersAsync(
            new AdminOrdersQuery(1, 25, PaymentProvider: "Stripe"), CancellationToken.None);
        Assert.Equal(8, byProvider.TotalCount);

        var byCustomer = await repo.GetAdminOrdersAsync(
            new AdminOrdersQuery(1, 25, Customer: fixture.UserId), CancellationToken.None);
        Assert.Equal(8, byCustomer.TotalCount);

        var byDateWindow = await repo.GetAdminOrdersAsync(
            new AdminOrdersQuery(1, 25, DateFromUtc: t0.AddMinutes(5), DateToUtc: t0.AddMinutes(6)), CancellationToken.None);
        Assert.Equal([refundedSucceeded.OrderId, partialUnknown.OrderId], byDateWindow.Items.Select(x => x.OrderId).ToArray());
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task RefundReadOperationsVerifyCapacityHistoryRequestDetailChargesAndExternalRefunds()
    {
        await using var fixture = await AdminReadFixture.CreateAsync();
        var t0 = SqlTestDatabase.Now;
        var order = await fixture.CreateOrderAsync(t0, OrderStatuses.Confirmed, PaymentStatuses.Paid, 100m, 10000);

        // 1. Reserve 2500 -> Approve -> Succeed
        await using (var db1 = await SqlTestDatabase.OpenAsync())
        {
            var repo = new RefundRepository(db1);
            var cmd1 = fixture.Command(order, 2500, "r1");
            var req1 = (await repo.ReserveAsync(cmd1, fixture.UserId, fixture.KeyHash("r1"), fixture.Fingerprint(order, cmd1),
                order.Evidence, [], 0, t0, 15, CancellationToken.None)).Request;
            await repo.ApproveAndMarkDispatchingAsync(req1.Id, fixture.ApproverId, t0.AddMinutes(1),
                order.Evidence, [], 0, CancellationToken.None);
            await repo.ApplyProviderStateAsync(req1.Id, new ProviderRefundEvidence(
                "re_1_" + fixture.Token, order.Evidence.ChargeReference, order.Evidence.PaymentIntentReference,
                req1.Id.ToString("D"), 2500, "EGP", "succeeded", false, t0.AddMinutes(2), true),
                t0.AddMinutes(2), "Webhook", CancellationToken.None);

            // 2. Reserve another 1500 (still Reserved)
            var cmd2 = fixture.Command(order, 1500, "r2");
            await repo.ReserveAsync(cmd2, fixture.UserId, fixture.KeyHash("r2"), fixture.Fingerprint(order, cmd2),
                order.Evidence, [], 2500, t0.AddMinutes(3), 15, CancellationToken.None);
        }

        // 3. Add external refund (1000 NeedsReview, counts against capacity)
        await fixture.AddExternalRefundAsync(order, 1000, "succeeded", true, "NeedsReview");

        await using var readDb = await SqlTestDatabase.OpenAsync();
        var reader = new RefundRepository(readDb);

        var charges = await reader.GetRefundChargesAsync(order.OrderId, CancellationToken.None);
        var chargeView = Assert.Single(charges);
        Assert.Equal(order.ChargeId, chargeView.TransactionId);
        Assert.Equal(10000, chargeView.CapturedAmountMinor);
        Assert.Equal("EGP", chargeView.CurrencyCode);

        var external = await reader.GetExternalRefundsAsync(order.OrderId, CancellationToken.None);
        var extView = Assert.Single(external);
        Assert.Equal("NeedsReview", extView.ReconciliationStatus);
        Assert.True(extView.CountsAgainstCapacity);
        Assert.Equal(1000, extView.AmountMinor);

        var history = await reader.GetOrderRequestsAsync(order.OrderId, CancellationToken.None);
        Assert.Equal(2, history.Count);
        var settledDetail = history.Single(x => x.Request.Status == RefundRequestStatuses.Succeeded);
        Assert.Equal([1, 2, 3], settledDetail.Transitions.Select(t => t.SequenceNumber).ToArray());

        var fetchedDetail = await reader.GetRequestDetailAsync(order.OrderId, settledDetail.Request.Id, CancellationToken.None);
        Assert.NotNull(fetchedDetail);
        Assert.Equal(settledDetail.Request.Id, fetchedDetail!.Request.Id);
        Assert.Null(await reader.GetRequestDetailAsync(order.OrderId + 99999, settledDetail.Request.Id, CancellationToken.None));

        // Remaining capacity = 10000 - 2500 (settled) - 1500 (reserved) - 1000 (external) = 5000
        var capacity = await reader.GetCapacityAsync(order.OrderId, order.ChargeId, CancellationToken.None);
        Assert.Equal(10000, capacity.CapturedAmountMinor);
        Assert.Equal(5000, capacity.AvailableRefundMinor);
        Assert.True(capacity.CanRefund);
    }

    [Fact]
    public async Task AdminOrdersControllerRejectsInvalidFilterValuesAndSetsCanWriteFlag()
    {
        var stub = new StubRefundService();
        var controller = new AdminRefundsController(stub, new StubAuthorizationService(canWrite: false))
        {
            ControllerContext = new ControllerContext
            {
                HttpContext = new DefaultHttpContext
                {
                    User = new ClaimsPrincipal(new ClaimsIdentity([new Claim(ClaimTypes.NameIdentifier, "auditor-1")], "Test"))
                }
            }
        };

        var badPay = Assert.IsType<BadRequestObjectResult>(await controller.AdminOrders(paymentStatus: "invalid_status"));
        Assert.Contains("payment_status_filter_invalid", badPay.Value!.ToString());

        var badProvider = Assert.IsType<BadRequestObjectResult>(await controller.AdminOrders(paymentProvider: "UnknownProvider"));
        Assert.Contains("payment_provider_filter_invalid", badProvider.Value!.ToString());

        var badFulfillment = Assert.IsType<BadRequestObjectResult>(await controller.AdminOrders(fulfillmentStatus: "Bogus"));
        Assert.Contains("fulfillment_status_filter_invalid", badFulfillment.Value!.ToString());

        var badRefund = Assert.IsType<BadRequestObjectResult>(await controller.AdminOrders(refundStatus: "bogus"));
        Assert.Contains("refund_status_filter_invalid", badRefund.Value!.ToString());

        var ok = Assert.IsType<OkObjectResult>(await controller.AdminOrders(1, 25, "PartiallyRefunded", "NeedsReview"));
        var page = Assert.IsType<AdminRefundOrdersPage>(ok.Value);
        Assert.False(page.CanWrite);
        Assert.Equal(("PartiallyRefunded", "NeedsReview"), stub.LastFilter);
    }

    private sealed class AdminReadFixture : IAsyncDisposable
    {
        public string Token { get; } = Guid.NewGuid().ToString("N");
        public string UserId => SqlTestDatabase.RunPrefix + "admin-read-u-" + Token;
        public string ApproverId => SqlTestDatabase.RunPrefix + "admin-read-a-" + Token;
        private readonly List<int> _orderIds = [];
        private int _seq;

        public sealed record OrderSeed(int OrderId, Guid AttemptId, Guid ChargeId, OriginalChargeEvidence Evidence, string Token);

        public static async Task<AdminReadFixture> CreateAsync()
        {
            var f = new AdminReadFixture();
            await using var db = await SqlTestDatabase.OpenAsync();
            db.Users.Add(new ApplicationUser
            {
                Id = f.UserId,
                UserName = f.UserId,
                NormalizedUserName = f.UserId.ToUpperInvariant(),
                Email = f.UserId + "@example.test",
                NormalizedEmail = (f.UserId + "@example.test").ToUpperInvariant(),
                FirstName = "AdminRead",
                LastName = f.Token
            });
            db.Users.Add(new ApplicationUser { Id = f.ApproverId, UserName = f.ApproverId, NormalizedUserName = f.ApproverId.ToUpperInvariant() });
            await db.SaveChangesAsync();
            return f;
        }

        public async Task<OrderSeed> CreateOrderAsync(DateTime orderDate, string orderStatus, string paymentStatus, decimal total, long amountMinor)
        {
            var idx = Interlocked.Increment(ref _seq);
            var itemToken = $"{Token}_{idx}";
            await using var db = await SqlTestDatabase.OpenAsync();
            var order = new Order
            {
                UserId = UserId,
                OrderDate = orderDate,
                Status = orderStatus,
                PaymentStatus = paymentStatus,
                CurrencyCode = "EGP",
                TotalAmount = total
            };
            db.Orders.Add(order);
            await db.SaveChangesAsync();
            _orderIds.Add(order.Id);

            var attemptId = Guid.NewGuid();
            var chargeId = Guid.NewGuid();
            db.PaymentAttempts.Add(new PaymentAttempt
            {
                Id = attemptId,
                OrderId = order.Id,
                UserId = UserId,
                Provider = "Stripe",
                AmountMinor = amountMinor,
                CurrencyCode = "EGP",
                Status = PaymentAttemptStatuses.Succeeded,
                ClientIdempotencyKeyHash = Hash("att-" + itemToken),
                RequestFingerprint = "FULL_ORDER_EGP_V1",
                ProviderIdempotencyKey = "pi-idem-" + itemToken,
                CreatedAtUtc = orderDate,
                UpdatedAtUtc = orderDate
            });
            db.PaymentTransactions.Add(new PaymentTransaction
            {
                Id = chargeId,
                OrderId = order.Id,
                PaymentAttemptId = attemptId,
                Provider = "Stripe",
                ProviderTransactionReference = "pi_" + itemToken,
                ProviderChargeReference = "ch_" + itemToken,
                Type = PaymentTransactionTypes.Charge,
                Status = PaymentTransactionStatuses.Succeeded,
                AmountMinor = amountMinor,
                CurrencyCode = "EGP",
                ProviderTransactionAtUtc = orderDate,
                ProviderCreatedAtUtc = orderDate,
                ProviderCollectedAtUtc = orderDate,
                VerifiedAtUtc = orderDate
            });
            await db.SaveChangesAsync();

            var evidence = new OriginalChargeEvidence(chargeId, order.Id, attemptId, "Stripe",
                "pi_" + itemToken, "ch_" + itemToken, amountMinor, 0, "EGP", false, true, true, false);
            return new OrderSeed(order.Id, attemptId, chargeId, evidence, itemToken);
        }

        public async Task<Guid> AddRefundRequestAsync(OrderSeed order, long amountMinor, string status, DateTime atUtc,
            string? providerRef = null, bool withRefundTx = false)
        {
            var idx = Interlocked.Increment(ref _seq);
            var reqId = Guid.NewGuid();
            await using var db = await SqlTestDatabase.OpenAsync();
            Guid? resultTxId = null;
            if (withRefundTx)
            {
                resultTxId = Guid.NewGuid();
                db.PaymentTransactions.Add(new PaymentTransaction
                {
                    Id = resultTxId.Value,
                    OrderId = order.OrderId,
                    PaymentAttemptId = order.AttemptId,
                    RelatedTransactionId = order.ChargeId,
                    Provider = "Stripe",
                    ProviderTransactionReference = providerRef ?? $"re_{order.Token}_{idx}",
                    ProviderChargeReference = order.Evidence.ChargeReference,
                    Type = PaymentTransactionTypes.Refund,
                    Status = PaymentTransactionStatuses.Succeeded,
                    AmountMinor = amountMinor,
                    CurrencyCode = "EGP",
                    ProviderTransactionAtUtc = atUtc,
                    ProviderCreatedAtUtc = atUtc,
                    ProviderCollectedAtUtc = atUtc,
                    VerifiedAtUtc = atUtc
                });
            }

            db.PaymentRefundRequests.Add(new PaymentRefundRequest
            {
                Id = reqId,
                OrderId = order.OrderId,
                PaymentAttemptId = order.AttemptId,
                OriginalTransactionId = order.ChargeId,
                Provider = "Stripe",
                AmountMinor = amountMinor,
                CurrencyCode = "EGP",
                Status = status,
                RequestedByUserId = UserId,
                ReasonCategory = "CustomerCancellation",
                ReasonDetail = "Test seeded refund state",
                ClientIdempotencyKeyHash = Hash("req-" + idx),
                RequestFingerprint = Hash("fp-" + idx),
                ProviderIdempotencyKey = $"refund-{reqId:D}",
                DispatchDeadlineUtc = atUtc.AddMinutes(15),
                VerifiedPaymentIntentReference = order.Evidence.PaymentIntentReference,
                VerifiedChargeReference = order.Evidence.ChargeReference,
                VerifiedCapturedAmountMinor = order.Evidence.CapturedAmountMinor,
                ProviderRefundReference = providerRef ?? (withRefundTx ? $"re_{order.Token}_{idx}" : null),
                ResultTransactionId = resultTxId,
                CreatedAtUtc = atUtc,
                UpdatedAtUtc = atUtc
            });
            await db.SaveChangesAsync();
            return reqId;
        }

        public async Task AddExternalRefundAsync(OrderSeed order, long amountMinor, string providerStatus,
            bool countsAgainstCapacity, string reconciliationStatus, bool createLinkedTx = false)
        {
            var idx = Interlocked.Increment(ref _seq);
            var extRef = $"re_ext_{order.Token}_{idx}";
            await using var db = await SqlTestDatabase.OpenAsync();
            Guid? linkedTxId = null;
            if (createLinkedTx)
            {
                linkedTxId = Guid.NewGuid();
                db.PaymentTransactions.Add(new PaymentTransaction
                {
                    Id = linkedTxId.Value,
                    OrderId = order.OrderId,
                    PaymentAttemptId = order.AttemptId,
                    RelatedTransactionId = order.ChargeId,
                    Provider = "Stripe",
                    ProviderTransactionReference = extRef,
                    ProviderChargeReference = order.Evidence.ChargeReference,
                    Type = PaymentTransactionTypes.Refund,
                    Status = PaymentTransactionStatuses.Succeeded,
                    AmountMinor = amountMinor,
                    CurrencyCode = "EGP",
                    ProviderTransactionAtUtc = SqlTestDatabase.Now,
                    ProviderCreatedAtUtc = SqlTestDatabase.Now,
                    ProviderCollectedAtUtc = SqlTestDatabase.Now,
                    VerifiedAtUtc = SqlTestDatabase.Now
                });
            }
            db.ExternalProviderRefunds.Add(new ExternalProviderRefund
            {
                Id = Guid.NewGuid(),
                OriginalTransactionId = order.ChargeId,
                OrderId = order.OrderId,
                PaymentAttemptId = order.AttemptId,
                Provider = "Stripe",
                ProviderChargeReference = order.Evidence.ChargeReference,
                ProviderRefundReference = extRef,
                AmountMinor = amountMinor,
                CurrencyCode = "EGP",
                ProviderStatus = providerStatus,
                CountsAgainstCapacity = countsAgainstCapacity,
                ReconciliationStatus = reconciliationStatus,
                LinkedTransactionId = linkedTxId,
                DiscoveredAtUtc = SqlTestDatabase.Now,
                UpdatedAtUtc = SqlTestDatabase.Now
            });
            await db.SaveChangesAsync();
        }

        public RefundCreateCommand Command(OrderSeed order, long amount, string key) =>
            new(order.OrderId, order.ChargeId, amount, "CustomerCancellation", "Test refund read suite", key);
        public string KeyHash(string key) => Hash("key-" + key);
        public string Fingerprint(OrderSeed order, RefundCreateCommand cmd) =>
            RefundIdempotencyFingerprint.Request(order.ChargeId, order.OrderId, cmd.AmountMinor, "EGP", cmd.ReasonCategory, cmd.ReasonDetail);
        private string Hash(string text) => Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(Token + text)));

        public async ValueTask DisposeAsync()
        {
            await using var db = await SqlTestDatabase.OpenAsync();
            var requestIds = await db.PaymentRefundRequests.Where(x => _orderIds.Contains(x.OrderId)).Select(x => x.Id).ToListAsync();
            await db.PaymentRefundTransitions.Where(x => requestIds.Contains(x.RefundRequestId)).ExecuteDeleteAsync();
            await db.ExternalProviderRefunds.Where(x => _orderIds.Contains(x.OrderId)).ExecuteDeleteAsync();
            await db.PaymentRefundRequests.Where(x => _orderIds.Contains(x.OrderId)).ExecuteDeleteAsync();
            await db.PaymentTransactions.Where(x => _orderIds.Contains(x.OrderId)).ExecuteDeleteAsync();
            await db.PaymentAttempts.IgnoreQueryFilters().Where(x => _orderIds.Contains(x.OrderId)).ExecuteDeleteAsync();
            await db.Orders.IgnoreQueryFilters().Where(x => _orderIds.Contains(x.Id)).ExecuteDeleteAsync();
            await db.Users.Where(x => x.Id == UserId || x.Id == ApproverId).ExecuteDeleteAsync();
        }
    }

    private sealed class StubAuthorizationService(bool canWrite) : IAuthorizationService
    {
        public Task<AuthorizationResult> AuthorizeAsync(ClaimsPrincipal user, object? resource, IEnumerable<IAuthorizationRequirement> requirements) =>
            Task.FromResult(canWrite ? AuthorizationResult.Success() : AuthorizationResult.Failed());
        public Task<AuthorizationResult> AuthorizeAsync(ClaimsPrincipal user, object? resource, string policyName) =>
            Task.FromResult(canWrite ? AuthorizationResult.Success() : AuthorizationResult.Failed());
    }

    private sealed class StubRefundService : IRefundService
    {
        public (string? Payment, string? Refund) LastFilter { get; private set; }
        public Task<AdminRefundOrdersPage> GetAdminOrdersAsync(int page, int pageSize, string? paymentStatus, string? refundStatus, CancellationToken cancellationToken)
        {
            LastFilter = (paymentStatus, refundStatus);
            return Task.FromResult(new AdminRefundOrdersPage(page, pageSize, 0, []));
        }
        public Task<IReadOnlyList<RefundChargeView>> GetRefundChargesAsync(int orderId, CancellationToken ct) => throw new NotImplementedException();
        public Task<IReadOnlyList<ExternalRefundView>> GetExternalRefundsAsync(int orderId, CancellationToken ct) => throw new NotImplementedException();
        public Task<RefundCapacityView> GetCapacityAsync(int orderId, Guid txId, CancellationToken ct) => throw new NotImplementedException();
        public Task<RefundRequestView> RequestAsync(RefundCreateCommand cmd, string actor, CancellationToken ct) => throw new NotImplementedException();
        public Task<RefundRequestView> ApproveAndDispatchAsync(Guid id, string actor, CancellationToken ct) => throw new NotImplementedException();
        public Task<RefundRequestView> ReconcileAsync(Guid id, CancellationToken ct) => throw new NotImplementedException();
        public Task<RefundRequestView> ResolveReviewAsync(Guid id, string actor, string action, string note, CancellationToken ct) => throw new NotImplementedException();
        public Task<RefundRequestView?> GetRequestAsync(Guid id, CancellationToken ct) => throw new NotImplementedException();
        public Task<IReadOnlyList<RefundRequestDetail>> GetOrderRequestsAsync(int orderId, CancellationToken ct) => throw new NotImplementedException();
        public Task<RefundRequestDetail?> GetRequestDetailAsync(int orderId, Guid id, CancellationToken ct) => throw new NotImplementedException();
    }
}
