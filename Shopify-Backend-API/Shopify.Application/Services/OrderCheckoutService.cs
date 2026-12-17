using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Shopify.Application.DTO.Orders;

namespace Shopify.Application.Services;

public sealed class OrderCheckoutService(
    IOrderCheckoutRepository repository,
    ICheckoutQuoteTokenService quoteTokens,
    OrderCheckoutOptions options,
    MultiPaymentOptions? multiPaymentOptions = null,
    PaymentScheduleCalculator? scheduleCalculator = null) : IOrderCheckoutService
{
    private readonly OrderCheckoutOptions _options = options;
    private readonly MultiPaymentOptions _multiPayment = multiPaymentOptions ?? new();
    private readonly PaymentScheduleCalculator _schedules = scheduleCalculator ?? new();

    public async Task<CheckoutQuoteResponse> CreateQuoteAsync(
        string userId, OrderCheckoutRequest request, CancellationToken cancellationToken)
    {
        EnsurePaymentPlanEnabled(request.PaymentPlan);
        var (calculation, requestFingerprint, calculationFingerprint) =
            await CalculateAsync(userId, request, cancellationToken);
        _ = await ValidatePaymentPlanAsync(request.PaymentPlan, calculation, cancellationToken);
        var expiresAt = DateTime.UtcNow.AddMinutes(_options.QuoteLifetimeMinutes);
        var token = quoteTokens.Protect(userId, requestFingerprint, calculationFingerprint, expiresAt);
        return ToQuote(calculation, expiresAt, token);
    }

    public async Task<SnplPreviewResponse> PreviewSnplAsync(string userId, SnplPreviewRequest request,
        CancellationToken cancellationToken)
    {
        if (!_multiPayment.Enabled || !_multiPayment.SnplEnabled)
            throw new OrderCheckoutException(HttpStatusCode.ServiceUnavailable,
                "SNPL is not enabled.", "snpl_unavailable");
        var checkout = new OrderCheckoutRequest
        {
            Items = request.Items.ToList(), ShippingOptionId = request.ShippingOptionId,
            PromotionCode = request.PromotionCode, CustomerName = "Preview", CustomerEmail = "preview@example.invalid",
            CustomerPhone = "+20000000000", ShippingStreet = "Preview", ShippingCity = "Preview",
            ShippingGovernorate = "Preview"
        };
        var (calculation, _, _) = await CalculateAsync(userId, checkout, cancellationToken);
        var totalMinor = Shopify.Domain.Entities.Money.ToPaymentMinorUnits(calculation.Total, calculation.Currency);
        try
        {
            var schedule = _schedules.CalculateSnpl(totalMinor, request.InstallmentCount,
                request.DownPaymentPercent, request.IntervalDays, DateTime.UtcNow);
            return new(totalMinor, calculation.Currency, schedule);
        }
        catch (Exception exception) when (exception is ArgumentException or OverflowException)
        { throw new OrderCheckoutException(HttpStatusCode.BadRequest, exception.Message, "snpl_schedule_invalid"); }
    }

    public Task<PaymentPlanResponse?> GetPaymentPlanAsync(string userId, int orderId, CancellationToken cancellationToken) =>
        repository.GetPaymentPlanAsync(userId, orderId, cancellationToken);

    public Task<IReadOnlyList<PaymentPlanResponse>> GetAdminPaymentPlansAsync(int limit, CancellationToken cancellationToken)
    {
        EnsureMultiPaymentEnabled();
        if (limit is < 1 or > 100)
            throw new OrderCheckoutException(HttpStatusCode.BadRequest, "Limit must be between 1 and 100.", "invalid_limit");
        return repository.GetAdminPaymentPlansAsync(limit, cancellationToken);
    }

    public Task<PaymentPlanResponse?> CancelPaymentPlanAsync(int orderId, string reason, DateTime nowUtc,
        CancellationToken cancellationToken)
    {
        EnsureMultiPaymentEnabled();
        if (string.IsNullOrWhiteSpace(reason) || reason.Trim().Length > 300)
            throw new OrderCheckoutException(HttpStatusCode.BadRequest,
                "A cancellation reason of 1 to 300 characters is required.", "invalid_cancellation_reason");
        return repository.CancelPaymentPlanAsync(orderId, reason.Trim(), nowUtc, cancellationToken);
    }

    private void EnsureMultiPaymentEnabled()
    {
        if (!_multiPayment.Enabled)
            throw new OrderCheckoutException(HttpStatusCode.ServiceUnavailable,
                "Multi-Payment is not enabled.", "payment_plan_unavailable");
    }

    public async Task<OrderSummaryResponse> CreateOrderAsync(
        string userId, string idempotencyKey, CreateOrderRequest request, CancellationToken cancellationToken)
    {
        if (string.IsNullOrWhiteSpace(idempotencyKey) || idempotencyKey.Length > 128)
            throw new OrderCheckoutException(HttpStatusCode.BadRequest, "Idempotency-Key must contain 1 to 128 characters.");
        ValidateRequest(request);
        idempotencyKey = Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(idempotencyKey.Trim())));
        var requestedFingerprint = RequestFingerprint(userId, request);
        var priorOrder = await repository.FindIdempotentOrderAsync(userId, idempotencyKey, requestedFingerprint, cancellationToken);
        if (priorOrder is not null) return priorOrder;
        if (!quoteTokens.TryUnprotect(request.QuoteToken, out var quoteUser, out var quoteRequest,
                out var quoteCalculation, out var quoteExpiresAt))
            throw new OrderCheckoutException(HttpStatusCode.BadRequest, "The checkout quote is invalid. Request a new quote.");
        if (!string.Equals(userId, quoteUser, StringComparison.Ordinal))
            throw new OrderCheckoutException(HttpStatusCode.Conflict, "The checkout quote belongs to a different user.");
        if (DateTime.UtcNow >= quoteExpiresAt)
            throw new OrderCheckoutException(HttpStatusCode.Conflict,
                "The checkout quote expired. Request a new quote and confirm it.", "checkout_quote_expired");

        var (calculation, requestFingerprint, calculationFingerprint) =
            await CalculateAsync(userId, request, cancellationToken);
        if (!FixedTimeEquals(quoteRequest, requestFingerprint) || !FixedTimeEquals(quoteCalculation, calculationFingerprint))
            throw new OrderCheckoutException(HttpStatusCode.Conflict,
                "Checkout pricing or details changed. Request a refreshed quote and confirm the new total.",
                "checkout_quote_changed");

        calculation = await ValidatePaymentPlanAsync(request.PaymentPlan, calculation, cancellationToken);

        var reservationMinutes = _options.ReservationMinutes
            ?? throw new InvalidOperationException("Checkout:ReservationMinutes must be configured.");
        var now = DateTime.UtcNow;
        return await repository.CreateOrderAtomicallyAsync(
            userId, idempotencyKey.Trim(), requestFingerprint, calculation, request,
            now, now.AddMinutes(reservationMinutes), cancellationToken);
    }

    private async Task<CheckoutCalculation> ValidatePaymentPlanAsync(
        Shopify.Application.DTO.Orders.PaymentPlanRequest? planRequest, CheckoutCalculation calculation,
        CancellationToken cancellationToken)
    {
        if (planRequest is null) return calculation;
        EnsurePaymentPlanEnabled(planRequest);

        var totalMinor = Shopify.Domain.Entities.Money.ToPaymentMinorUnits(calculation.Total, calculation.Currency);
        var created = DateTime.UtcNow;
        if (planRequest.Mode == "Split")
        {
            if (planRequest.Leg1 is null || planRequest.Leg2 is null || planRequest.Leg1.DeclaredBankId is null ||
                planRequest.Leg1.DeclaredBankProductId is null || planRequest.Leg2.DeclaredBankId is null ||
                planRequest.Leg2.DeclaredBankProductId is null)
                throw new OrderCheckoutException(HttpStatusCode.BadRequest,
                    "Both Split legs require customer-declared bank and card product references.", "split_bank_declaration_required");
            var productBanks = await repository.GetBankProductOwnersAsync(
                [planRequest.Leg1.DeclaredBankProductId.Value, planRequest.Leg2.DeclaredBankProductId.Value], cancellationToken);
            try
            {
                PaymentScheduleCalculator.ValidateSplit(totalMinor, planRequest.Leg1.AmountMinor, planRequest.Leg2.AmountMinor,
                    planRequest.Leg1.DeclaredBankId.Value,
                    productBanks.GetValueOrDefault(planRequest.Leg1.DeclaredBankProductId.Value),
                    planRequest.Leg2.DeclaredBankId.Value,
                    productBanks.GetValueOrDefault(planRequest.Leg2.DeclaredBankProductId.Value));
            }
            catch (ArgumentException exception)
            { throw new OrderCheckoutException(HttpStatusCode.BadRequest, exception.Message, "split_plan_invalid"); }
            return calculation with { PaymentPlan = new PaymentPlanCheckout("SplitTwoCard", 2, null,
                created.AddMinutes(_multiPayment.SplitWindowMinutes),
                [new(1, "SplitLeg", planRequest.Leg1.AmountMinor, created, null,
                     planRequest.Leg1.DeclaredBankId, planRequest.Leg1.DeclaredBankProductId),
                 new(2, "SplitLeg", planRequest.Leg2.AmountMinor, created, null,
                     planRequest.Leg2.DeclaredBankId, planRequest.Leg2.DeclaredBankProductId)]) };
        }

        if (planRequest.InstallmentCount is null || planRequest.IntervalDays is null || planRequest.DownPaymentPercent is null ||
            planRequest.DownPaymentPercent.Value != decimal.Truncate(planRequest.DownPaymentPercent.Value))
            throw new OrderCheckoutException(HttpStatusCode.BadRequest, "SNPL schedule parameters are invalid.", "snpl_schedule_invalid");
        try
        {
            var schedule = _schedules.CalculateSnpl(totalMinor, planRequest.InstallmentCount.Value,
                decimal.ToInt32(planRequest.DownPaymentPercent.Value), planRequest.IntervalDays.Value, created);
            return calculation with { PaymentPlan = new PaymentPlanCheckout("ScheduledSnpl", schedule.Count,
                planRequest.IntervalDays.Value, schedule[^1].GraceEndsAtUtc ?? schedule[^1].DueAtUtc,
                schedule.Select(x => new PaymentPlanInstallmentCheckout(x.SequenceNumber, x.Kind, x.AmountMinor,
                    x.DueAtUtc, x.GraceEndsAtUtc, null, null)).ToArray()) };
        }
        catch (Exception exception) when (exception is ArgumentException or OverflowException)
        { throw new OrderCheckoutException(HttpStatusCode.BadRequest, exception.Message, "snpl_schedule_invalid"); }
    }

    private void EnsurePaymentPlanEnabled(Shopify.Application.DTO.Orders.PaymentPlanRequest? planRequest)
    {
        if (planRequest is null) return;
        if (planRequest.Mode is not ("Split" or "Snpl"))
            throw new OrderCheckoutException(HttpStatusCode.BadRequest,
                "The requested payment plan is invalid.", "payment_plan_invalid");
        var enabled = _multiPayment.Enabled && (planRequest.Mode == "Split"
            ? _multiPayment.SplitEnabled && _multiPayment.BankDirectoryEnabled
            : _multiPayment.SnplEnabled);
        if (!enabled)
            throw new OrderCheckoutException(HttpStatusCode.ServiceUnavailable,
                "The selected payment plan is not enabled.", "payment_plan_unavailable");
    }

    public Task<PagedOrdersResponse> GetOrdersAsync(string userId, int page, int pageSize, CancellationToken cancellationToken)
    {
        if (page < 1) throw new OrderCheckoutException(HttpStatusCode.BadRequest, "Page must be at least 1.");
        if (pageSize is < 1 or > 50) throw new OrderCheckoutException(HttpStatusCode.BadRequest, "PageSize must be between 1 and 50.");
        return repository.GetOrdersAsync(userId, page, pageSize, cancellationToken);
    }

    public Task<OrderSummaryResponse?> GetOrderAsync(string userId, int orderId, CancellationToken cancellationToken) =>
        repository.GetOrderAsync(userId, orderId, cancellationToken);

    public Task<OrderSummaryResponse> CancelOrderAsync(string userId, int orderId, CancellationToken cancellationToken) =>
        repository.CancelOrderAsync(userId, orderId, DateTime.UtcNow, cancellationToken);

    private async Task<(CheckoutCalculation Calculation, string RequestFingerprint, string CalculationFingerprint)> CalculateAsync(
        string userId, OrderCheckoutRequest request, CancellationToken cancellationToken)
    {
        ValidateRequest(request);
        var requestFingerprint = RequestFingerprint(userId, request);

        var lines = await repository.LoadLinesAsync(request.Items, cancellationToken);
        if (lines.Count != request.Items.Count)
            throw new OrderCheckoutException(HttpStatusCode.BadRequest, "One or more products do not exist.");
        var byId = lines.ToDictionary(x => x.ProductId);
        var orderedLines = request.Items.OrderBy(x => x.ProductId).Select(item =>
        {
            var line = byId[item.ProductId] with { Quantity = item.Quantity };
            if (line.AvailableQuantity < item.Quantity)
                throw new OrderCheckoutException(HttpStatusCode.Conflict,
                    $"Insufficient inventory for product {item.ProductId}.", "inventory_unavailable");
            return line;
        }).ToArray();
        if (orderedLines.Any(line => line.UnitPrice < 0m || line.ProductName.Length > 200))
            throw new OrderCheckoutException(HttpStatusCode.Conflict, "A product has invalid checkout data. Please contact support.");

        decimal subtotal;
        try
        {
            subtotal = RoundMoney(orderedLines.Aggregate(0m, (sum, line) => checked(sum + checked(line.UnitPrice * line.Quantity))));
        }
        catch (OverflowException)
        {
            throw new OrderCheckoutException(HttpStatusCode.BadRequest, "Order total exceeds supported monetary limits.");
        }

        var promotion = NormalizePromotion(request.PromotionCode);
        var discount = CalculateDiscount(subtotal, promotion);
        var shipping = request.ShippingOptionId.Trim().ToLowerInvariant() switch
        {
            "standard" => _options.StandardShippingAmount ?? throw new InvalidOperationException("Standard shipping is not configured."),
            "express" => _options.ExpressShippingAmount ?? throw new InvalidOperationException("Express shipping is not configured."),
            _ => throw new OrderCheckoutException(HttpStatusCode.BadRequest, "Unsupported shipping option.")
        };
        var taxRate = _options.TaxRate ?? throw new InvalidOperationException("Checkout:TaxRate must be configured.");
        var tax = RoundMoney(checked((subtotal - discount + shipping) * taxRate));
        var total = RoundMoney(checked(subtotal - discount + shipping + tax));
        const decimal maxOrderAmount = 9999999999999999.99m;
        if (subtotal > maxOrderAmount || discount > maxOrderAmount || shipping > maxOrderAmount ||
            tax > maxOrderAmount || total > maxOrderAmount)
            throw new OrderCheckoutException(HttpStatusCode.BadRequest, "Order total exceeds the supported currency precision.");
        try { _ = Shopify.Domain.Entities.Money.ToPaymentMinorUnits(total, "EGP"); }
        catch (Exception exception) when (exception is ArgumentException or OverflowException)
        {
            throw new OrderCheckoutException(HttpStatusCode.BadRequest,
                "Order total is outside the supported payment range.", "payment_amount_out_of_range");
        }
        var calculation = new CheckoutCalculation(orderedLines, subtotal, discount, shipping, tax, total, "EGP", promotion);
        var calculationFingerprint = Fingerprint(new
        {
            currency = calculation.Currency,
            lines = orderedLines.Select(x => new { x.ProductId, x.ProductName, x.UnitPrice, x.Quantity }),
            subtotal, discount, shipping, tax, total, promotion
        });
        return (calculation, requestFingerprint, calculationFingerprint);
    }

    private void ValidateRequest(OrderCheckoutRequest request)
    {
        if (request.Items is null || request.Items.Count < 1 || request.Items.Count > _options.MaxLines)
            throw new OrderCheckoutException(HttpStatusCode.BadRequest, $"Provide between 1 and {_options.MaxLines} order lines.");
        if (request.Items.Any(x => x.ProductId <= 0 || x.Quantity <= 0 || x.Quantity > _options.MaxQuantityPerLine))
            throw new OrderCheckoutException(HttpStatusCode.BadRequest, $"Each quantity must be between 1 and {_options.MaxQuantityPerLine}.");
        if (request.Items.GroupBy(x => x.ProductId).Any(group => group.Count() > 1))
            throw new OrderCheckoutException(HttpStatusCode.BadRequest, "Duplicate product lines are not allowed.");
        if (!string.Equals(request.ShippingOptionId, "standard", StringComparison.OrdinalIgnoreCase) &&
            !string.Equals(request.ShippingOptionId, "express", StringComparison.OrdinalIgnoreCase))
            throw new OrderCheckoutException(HttpStatusCode.BadRequest, "Unsupported shipping option.");
        if (request.PromotionCode is not null && !_options.EnableDemoPromotions)
            throw new OrderCheckoutException(HttpStatusCode.BadRequest, "Promotions are not configured for this environment.");
        if (_options.TaxRate is null or < 0 or > 1)
            throw new InvalidOperationException("Checkout:TaxRate must be configured between 0 and 1.");
        if (_options.StandardShippingAmount is null or < 0 || _options.ExpressShippingAmount is null or < 0)
            throw new InvalidOperationException("Both checkout shipping amounts must be configured.");
    }

    private decimal CalculateDiscount(decimal subtotal, string? code)
    {
        if (code is null) return 0m;
        if (!_options.EnableDemoPromotions)
            throw new OrderCheckoutException(HttpStatusCode.BadRequest, "Promotions are not configured for this environment.");
        var amount = code switch
        {
            "GEARIX10" => RoundMoney(subtotal * 0.10m, 0),
            "GEARIX15" or "HARDWARE" or "TECH15" => RoundMoney(subtotal * 0.15m, 0),
            "SAVE1000" => subtotal > 1000m ? 1000m : RoundMoney(subtotal * 0.5m, 0),
            _ => throw new OrderCheckoutException(HttpStatusCode.BadRequest, "Promotion code is not valid.")
        };
        return Math.Min(amount, subtotal);
    }

    private static CheckoutQuoteResponse ToQuote(CheckoutCalculation calculation, DateTime expiresAt, string token) =>
        new(calculation.Lines.Select(x => new OrderLineResponse(
                x.ProductId, x.ProductName, x.Quantity, x.AvailableQuantity, x.UnitPrice,
                RoundMoney(x.UnitPrice * x.Quantity))).ToArray(),
            calculation.Subtotal, calculation.Discount, calculation.Shipping,
            calculation.Tax, calculation.Total, calculation.Currency, expiresAt, token);

    private static string? NormalizePromotion(string? value) => string.IsNullOrWhiteSpace(value) ? null : value.Trim().ToUpperInvariant();
    private static string RequestFingerprint(string userId, OrderCheckoutRequest request) => Fingerprint(new
    {
        userId,
        items = request.Items.OrderBy(x => x.ProductId).Select(x => new { x.ProductId, x.Quantity }),
        shipping = request.ShippingOptionId.Trim().ToLowerInvariant(),
        promotion = NormalizePromotion(request.PromotionCode),
        customerName = Normalize(request.CustomerName),
        customerEmail = request.CustomerEmail.Trim().ToLowerInvariant(),
        customerPhone = Normalize(request.CustomerPhone),
        street = Normalize(request.ShippingStreet),
        building = NormalizeOptional(request.ShippingBuilding),
        city = Normalize(request.ShippingCity),
        governorate = Normalize(request.ShippingGovernorate),
        paymentPlan = request.PaymentPlan
    });
    private static string Normalize(string value) => string.Join(' ', value.Trim().Split(' ', StringSplitOptions.RemoveEmptyEntries));
    private static string? NormalizeOptional(string? value) => string.IsNullOrWhiteSpace(value) ? null : Normalize(value);
    private static decimal RoundMoney(decimal value, int digits = 2) => decimal.Round(value, digits, MidpointRounding.AwayFromZero);
    private static string Fingerprint<T>(T value) => Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(JsonSerializer.Serialize(value))));
    private static bool FixedTimeEquals(string left, string right)
    {
        try { return CryptographicOperations.FixedTimeEquals(Convert.FromHexString(left), Convert.FromHexString(right)); }
        catch (FormatException) { return false; }
    }
}
