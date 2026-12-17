using System.Net;
using Shopify.Application.DTO.Orders;
using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Xunit;

namespace Shopify.Auth.Tests;

public sealed class OrderCheckoutServiceTests
{
    [Fact]
    public void MoneyConvertsExactlyToAndFromMinorUnits()
    {
        Assert.Equal(4500000L, Money.ToMinorUnits(45000m));
        Assert.Equal(45000m, Money.FromMinorUnits(4500000L));
    }

    [Fact]
    public void MoneyRejectsFractionsBeyondCurrencyPrecision()
    {
        Assert.Throws<ArgumentException>(() => Money.ToMinorUnits(1.001m));
    }

    [Fact]
    public void U2_MoneyBoundsRejectsNonPositiveUnsupportedAndOutOfRangeAmounts()
    {
        Assert.Equal(99_999_999L, Money.ToPaymentMinorUnits(999_999.99m, "EGP"));
        Assert.Throws<ArgumentOutOfRangeException>(() => Money.ToPaymentMinorUnits(0m, "EGP"));
        Assert.Throws<ArgumentOutOfRangeException>(() => Money.ToPaymentMinorUnits(-0.01m, "EGP"));
        Assert.Throws<ArgumentException>(() => Money.ToPaymentMinorUnits(1.001m, "EGP"));
        Assert.Throws<ArgumentOutOfRangeException>(() => Money.ToPaymentMinorUnits(1_000_000m, "EGP"));
        Assert.Throws<ArgumentException>(() => Money.ToPaymentMinorUnits(1m, "USD"));
        Assert.Throws<OverflowException>(() => Money.ToMinorUnits(decimal.MaxValue));
    }

    [Fact]
    public async Task QuoteUsesCurrentProductPricesAndDevelopmentCheckoutRules()
    {
        var repository = new FakeCheckoutRepository();
        var service = CreateService(repository);

        var quote = await service.CreateQuoteAsync("user-1", Request("GEARIX10", "express"), CancellationToken.None);

        Assert.Equal("EGP", quote.Currency);
        Assert.Equal(1500m, quote.Subtotal);
        Assert.Equal(150m, quote.Discount);
        Assert.Equal(120m, quote.Shipping);
        Assert.Equal(0m, quote.Tax);
        Assert.Equal(1470m, quote.Total);
        Assert.Equal(200, quote.Items.Single().AvailableQuantity);
    }

    [Fact]
    public async Task DuplicateProductLinesAreRejected()
    {
        var service = CreateService(new FakeCheckoutRepository());
        var request = Request();
        request.Items.Add(new OrderLineRequest { ProductId = 10, Quantity = 1 });

        var exception = await Assert.ThrowsAsync<OrderCheckoutException>(() =>
            service.CreateQuoteAsync("user-1", request, CancellationToken.None));

        Assert.Equal(HttpStatusCode.BadRequest, exception.StatusCode);
    }

    [Fact]
    public async Task MissingProductsAreRejected()
    {
        var repository = new FakeCheckoutRepository { Lines = [] };
        var service = CreateService(repository);

        var exception = await Assert.ThrowsAsync<OrderCheckoutException>(() =>
            service.CreateQuoteAsync("user-1", Request(), CancellationToken.None));

        Assert.Equal(HttpStatusCode.BadRequest, exception.StatusCode);
    }

    [Fact]
    public async Task PriceChangeAfterQuoteRequiresExplicitRefresh()
    {
        var repository = new FakeCheckoutRepository();
        var service = CreateService(repository);
        var request = Request();
        var quote = await service.CreateQuoteAsync("user-1", request, CancellationToken.None);
        var createRequest = CreateRequest(request, quote.QuoteToken);
        repository.Lines = [new CheckoutLineSnapshot(10, "Test product", 1600m, 1, 200)];

        var exception = await Assert.ThrowsAsync<OrderCheckoutException>(() =>
            service.CreateOrderAsync("user-1", "key-1", createRequest, CancellationToken.None));

        Assert.Equal(HttpStatusCode.Conflict, exception.StatusCode);
        Assert.Equal(0, repository.CreateCalls);
    }

    [Fact]
    public async Task RepeatedIdempotencyKeyReturnsSamePersistedOrderResult()
    {
        var repository = new FakeCheckoutRepository();
        var service = CreateService(repository);
        var request = Request();
        var quote = await service.CreateQuoteAsync("user-1", request, CancellationToken.None);
        var createRequest = CreateRequest(request, quote.QuoteToken);

        var first = await service.CreateOrderAsync("user-1", "key-1", createRequest, CancellationToken.None);
        var second = await service.CreateOrderAsync("user-1", "key-1", createRequest, CancellationToken.None);

        Assert.Equal(first.OrderId, second.OrderId);
        Assert.Equal(1, repository.CreateCalls);
        Assert.Equal("Unpaid", first.PaymentStatus);
        Assert.Equal(0m, first.ConfirmedPaidAmount);
        Assert.Equal(first.Total, first.RemainingAmount);
    }

    [Fact]
    public async Task SplitQuoteIsRejectedWhenMultiPaymentIsDisabled()
    {
        var repository = new FakeCheckoutRepository();
        var service = CreateService(repository, new MultiPaymentOptions { SplitEnabled = true, BankDirectoryEnabled = true });
        var request = SplitRequest(70_000, 80_000);

        var exception = await Assert.ThrowsAsync<OrderCheckoutException>(() =>
            service.CreateQuoteAsync("user-1", request, CancellationToken.None));

        Assert.Equal(HttpStatusCode.ServiceUnavailable, exception.StatusCode);
        Assert.Equal("payment_plan_unavailable", exception.Code);
        Assert.Equal(0, repository.CreateCalls);
    }

    [Fact]
    public async Task SplitQuoteIsRejectedWhenSplitFlagIsDisabled()
    {
        var repository = new FakeCheckoutRepository();
        var service = CreateService(repository, new MultiPaymentOptions { Enabled = true, BankDirectoryEnabled = true });
        var exception = await Assert.ThrowsAsync<OrderCheckoutException>(() =>
            service.CreateQuoteAsync("user-1", SplitRequest(70_000, 80_000), CancellationToken.None));
        Assert.Equal(HttpStatusCode.ServiceUnavailable, exception.StatusCode);
        Assert.Equal("payment_plan_unavailable", exception.Code);
    }

    [Fact]
    public async Task InvalidSplitDistributionIsRejectedDuringQuote()
    {
        var service = CreateService(new FakeCheckoutRepository(), EnabledSplitOptions());
        var exception = await Assert.ThrowsAsync<OrderCheckoutException>(() =>
            service.CreateQuoteAsync("user-1", SplitRequest(70_000, 70_000), CancellationToken.None));
        Assert.Equal(HttpStatusCode.BadRequest, exception.StatusCode);
        Assert.Equal("split_plan_invalid", exception.Code);
    }

    [Fact]
    public async Task ValidSplitRequestIsAcceptedByQuoteAndPersistedCalculation()
    {
        var repository = new FakeCheckoutRepository();
        var service = CreateService(repository, EnabledSplitOptions());
        var request = SplitRequest(70_000, 80_000);
        var quote = await service.CreateQuoteAsync("user-1", request, CancellationToken.None);
        var result = await service.CreateOrderAsync("user-1", "split-valid", CreateRequest(request, quote.QuoteToken), CancellationToken.None);
        Assert.Equal(1, repository.CreateCalls);
        Assert.Equal("Split", result.PaymentMode);
    }

    private static OrderCheckoutService CreateService(FakeCheckoutRepository repository, MultiPaymentOptions? multiPayment = null) => new(
        repository, new FakeQuoteTokens(), new OrderCheckoutOptions
        {
            ReservationMinutes = 30,
            QuoteLifetimeMinutes = 5,
            MaxQuantityPerLine = 100,
            MaxLines = 50,
            StandardShippingAmount = 0m,
            ExpressShippingAmount = 120m,
            TaxRate = 0m,
            EnableDemoPromotions = true
        }, multiPayment);

    private static MultiPaymentOptions EnabledSplitOptions() => new()
    {
        Enabled = true, SplitEnabled = true, BankDirectoryEnabled = true
    };

    private static OrderCheckoutRequest SplitRequest(long first, long second)
    {
        var request = Request();
        request.PaymentPlan = new PaymentPlanRequest
        {
            Mode = "Split",
            Leg1 = new SplitPaymentLegRequest { AmountMinor = first, DeclaredBankId = 1, DeclaredBankProductId = 101 },
            Leg2 = new SplitPaymentLegRequest { AmountMinor = second, DeclaredBankId = 2, DeclaredBankProductId = 202 }
        };
        return request;
    }

    private static OrderCheckoutRequest Request(string? promo = null, string shipping = "standard") => new()
    {
        Items = [new OrderLineRequest { ProductId = 10, Quantity = 1 }],
        ShippingOptionId = shipping,
        PromotionCode = promo,
        CustomerName = "Test Customer",
        CustomerEmail = "test@example.test",
        CustomerPhone = "+201000000000",
        ShippingStreet = "Example Street",
        ShippingBuilding = "Apt 1",
        ShippingCity = "Cairo",
        ShippingGovernorate = "Cairo"
    };

    private static CreateOrderRequest CreateRequest(OrderCheckoutRequest request, string token) => new()
    {
        PaymentPlan = request.PaymentPlan,
        Items = request.Items,
        ShippingOptionId = request.ShippingOptionId,
        PromotionCode = request.PromotionCode,
        CustomerName = request.CustomerName,
        CustomerEmail = request.CustomerEmail,
        CustomerPhone = request.CustomerPhone,
        ShippingStreet = request.ShippingStreet,
        ShippingBuilding = request.ShippingBuilding,
        ShippingCity = request.ShippingCity,
        ShippingGovernorate = request.ShippingGovernorate,
        QuoteToken = token
    };

    private sealed class FakeQuoteTokens : ICheckoutQuoteTokenService
    {
        private readonly Dictionary<string, (string User, string Request, string Calculation, DateTime Expires)> _values = [];
        public string Protect(string userId, string requestFingerprint, string calculationFingerprint, DateTime expiresAtUtc)
        {
            var token = Guid.NewGuid().ToString("N");
            _values[token] = (userId, requestFingerprint, calculationFingerprint, expiresAtUtc);
            return token;
        }
        public bool TryUnprotect(string token, out string userId, out string requestFingerprint, out string calculationFingerprint, out DateTime expiresAtUtc)
        {
            if (_values.TryGetValue(token, out var value))
            {
                userId = value.User; requestFingerprint = value.Request;
                calculationFingerprint = value.Calculation; expiresAtUtc = value.Expires;
                return true;
            }
            userId = requestFingerprint = calculationFingerprint = string.Empty;
            expiresAtUtc = DateTime.MinValue;
            return false;
        }
    }

    private sealed class FakeCheckoutRepository : IOrderCheckoutRepository
    {
        private readonly Dictionary<(string User, string Key), (string Fingerprint, OrderSummaryResponse Order)> _orders = [];
        public IReadOnlyList<CheckoutLineSnapshot> Lines { get; set; } =
            [new CheckoutLineSnapshot(10, "Test product", 1500m, 1, 200)];
        public int CreateCalls { get; private set; }

        public Task<IReadOnlyList<CheckoutLineSnapshot>> LoadLinesAsync(IReadOnlyList<OrderLineRequest> items, CancellationToken cancellationToken) => Task.FromResult(Lines);
        public Task<IReadOnlyDictionary<int, int>> GetBankProductOwnersAsync(IReadOnlyList<int> productIds, CancellationToken cancellationToken) =>
            Task.FromResult<IReadOnlyDictionary<int, int>>(new Dictionary<int, int> { [101] = 1, [202] = 2 });
        public Task<PaymentPlanResponse?> GetPaymentPlanAsync(string userId, int orderId, CancellationToken cancellationToken) =>
            Task.FromResult<PaymentPlanResponse?>(null);

        public Task<OrderSummaryResponse?> FindIdempotentOrderAsync(string userId, string idempotencyKey, string requestFingerprint, CancellationToken cancellationToken)
        {
            if (!_orders.TryGetValue((userId, idempotencyKey), out var existing)) return Task.FromResult<OrderSummaryResponse?>(null);
            if (existing.Fingerprint != requestFingerprint)
                throw new OrderCheckoutException(HttpStatusCode.Conflict, "Idempotency key conflict.");
            return Task.FromResult<OrderSummaryResponse?>(existing.Order);
        }

        public Task<OrderSummaryResponse> CreateOrderAtomicallyAsync(string userId, string idempotencyKey, string requestFingerprint, CheckoutCalculation calculation, OrderCheckoutRequest request, DateTime nowUtc, DateTime reservationExpiresAtUtc, CancellationToken cancellationToken)
        {
            CreateCalls++;
            var order = new OrderSummaryResponse(1, nowUtc, "PendingPayment", "Unpaid", "EGP",
                calculation.Subtotal, calculation.Discount, calculation.Shipping, calculation.Tax,
                calculation.Total, 0m, calculation.Total, reservationExpiresAtUtc,
                request.CustomerName, request.CustomerEmail, request.CustomerPhone,
                request.ShippingStreet, request.ShippingBuilding, request.ShippingCity, request.ShippingGovernorate,
                calculation.Lines.Select(x => new OrderLineResponse(x.ProductId, x.ProductName, x.Quantity, null, x.UnitPrice, x.UnitPrice * x.Quantity)).ToArray(),
                request.PaymentPlan?.Mode);
            _orders[(userId, idempotencyKey)] = (requestFingerprint, order);
            return Task.FromResult(order);
        }

        public Task<PagedOrdersResponse> GetOrdersAsync(string userId, int page, int pageSize, CancellationToken cancellationToken) => throw new NotImplementedException();
        public Task<OrderSummaryResponse?> GetOrderAsync(string userId, int orderId, CancellationToken cancellationToken) => throw new NotImplementedException();
        public Task<OrderSummaryResponse> CancelOrderAsync(string userId, int orderId, DateTime nowUtc, CancellationToken cancellationToken) => throw new NotImplementedException();
        public Task<int> ExpireDueOrdersAsync(DateTime nowUtc, CancellationToken cancellationToken) => throw new NotImplementedException();
    }
}
