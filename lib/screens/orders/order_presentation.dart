import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';
import '../../models/order_summary.dart';
import '../../navigation/app_routes.dart';
import '../../state/app_store.dart';
import '../../widgets/app_chrome.dart';
import '../../widgets/catalog/product_artwork.dart';

typedef OrderSelection = ({OrderSummary order, Object scope});

extension OrderDisplay on OrderSummary {
  String dateLabel(BuildContext context) =>
      DateFormat.yMMMd(context.l10n.localeName).format(createdAtUtc.toLocal());
  String money(BuildContext context, num value) {
    final amount = NumberFormat(
      '#,##0.00',
      context.l10n.localeName,
    ).format(value);
    if (currency == null) return amount;
    return currency!.toUpperCase() == 'EGP'
        ? context.l10n.catCurrencyAmount(amount)
        : '$currency $amount';
  }

  String paymentLabel(BuildContext context) {
    final l = context.l10n;
    return switch (paymentStatus) {
      OrderPayment.unpaid => l.ordersUnpaid,
      OrderPayment.paid => l.ordersPaid,
      OrderPayment.partiallyPaid => l.ordersPartial,
      OrderPayment.refunded => l.ordersRefunded,
      OrderPayment.partiallyRefunded => l.ordersPartialRefund,
      OrderPayment.requiresReview => l.ordersReview,
      null => l.catUnavailable,
    };
  }
}

extension StatusDisplay on Fulfillment {
  String localizedLabel(BuildContext context) {
    final l = context.l10n;
    return switch (this) {
      Fulfillment.pendingPayment => l.ordersPending,
      Fulfillment.confirmed => l.shopConfirmed,
      Fulfillment.processing => l.shopProcessing,
      Fulfillment.shipped => l.ordersShipped,
      Fulfillment.delivered => l.shopDelivered,
      Fulfillment.cancelled => l.shopCancelled,
      Fulfillment.expired => l.ordersExpired,
    };
  }

  Color get color => switch (this) {
    Fulfillment.pendingPayment ||
    Fulfillment.processing => const Color(0xFFF59E0B),
    Fulfillment.confirmed || Fulfillment.shipped => const Color(0xFF15B8FF),
    Fulfillment.delivered => const Color(0xFF22C55E),
    Fulfillment.cancelled || Fulfillment.expired => const Color(0xFFEF4444),
  };
  IconData get icon => switch (this) {
    Fulfillment.pendingPayment => Icons.schedule,
    Fulfillment.confirmed ||
    Fulfillment.processing => Icons.inventory_2_outlined,
    Fulfillment.shipped => Icons.local_shipping_outlined,
    Fulfillment.delivered => Icons.check_circle_outline_rounded,
    Fulfillment.cancelled => Icons.cancel_outlined,
    Fulfillment.expired => Icons.timer_off_outlined,
  };
}

// The historical API has no image. Only borrow a visual from the same
// remote product. Never substitute its current name or price.
class OrderArtwork extends StatelessWidget {
  const OrderArtwork({super.key, required this.store, required this.item});
  final AppStore store;
  final OrderItemModel item;
  @override
  Widget build(BuildContext context) {
    final visual = store.isRemoteCatalog
        ? store.products
              .where(
                (p) =>
                    p.id == item.productId.toString() &&
                    p.name == item.productName,
              )
              .firstOrNull
        : null;
    if (visual != null) return ProductArtwork(product: visual);
    return Icon(
      Icons.inventory_2_outlined,
      size: 36,
      color: Theme.of(context).colorScheme.primary,
    );
  }
}

class OrdersNotice extends StatelessWidget {
  const OrdersNotice({
    super.key,
    required this.title,
    required this.signedOut,
    this.retry,
  });
  final String title;
  final bool signedOut;
  final VoidCallback? retry;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        GradientHeader(title: title, height: 74),
        Expanded(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  signedOut
                      ? context.l10n.ordersSignIn
                      : context.l10n.ordersError,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed:
                      retry ??
                      () => Navigator.pushNamed(
                        context,
                        signedOut ? AppRoutes.signIn : AppRoutes.orders,
                      ),
                  child: Text(
                    signedOut
                        ? context.l10n.authSignIn
                        : retry == null
                        ? context.l10n.shopMyOrders
                        : context.l10n.catRetry,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
