import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../l10n/l10n.dart';

import '../../data/mock_products.dart';
import '../../models/product.dart';
import '../../navigation/app_routes.dart';
import '../../theme/app_theme.dart';
import '../../theme/gearix_shapes.dart';
import '../../widgets/app_chrome.dart';
import '../../widgets/catalog/catalog_formatters.dart';
import '../../widgets/catalog/product_artwork.dart';
import '../../widgets/gearix_account_ui.dart';
import '../checkout/checkout_models.dart';

enum OrderStatus {
  processing('Processing', Color(0xFFF59E0B)),
  inTransit('In Transit', Color(0xFF15B8FF)),
  delivered('Delivered', Color(0xFF22C55E)),
  cancelled('Cancelled', Color(0xFFEF4444));

  const OrderStatus(this.label, this.color);

  final String label;
  final Color color;

  String localizedLabel(BuildContext context) => switch (this) {
    processing => context.l10n.shopProcessing,
    inTransit => context.l10n.shopInTransit,
    delivered => context.l10n.shopDelivered,
    cancelled => context.l10n.shopCancelled,
  };

  IconData get icon => switch (this) {
    OrderStatus.processing => Icons.inventory_2_outlined,
    OrderStatus.inTransit => Icons.local_shipping_outlined,
    OrderStatus.delivered => Icons.check_circle_outline_rounded,
    OrderStatus.cancelled => Icons.cancel_outlined,
  };
}

String localizedOrderDate(BuildContext context, String value) {
  final date = DateTime.tryParse(value) ?? _parseLegacyOrderDate(value);
  return date == null
      ? value
      : DateFormat.yMMMd(context.l10n.localeName).format(date);
}

DateTime? _parseLegacyOrderDate(String value) {
  try {
    return DateFormat('MMM dd, yyyy', 'en').parseStrict(value);
  } on FormatException {
    return null;
  }
}

/// Translate app-owned payment descriptions while keeping unknown/user data intact.
String localizedOrderPayment(BuildContext context, String value) {
  for (final method in CheckoutPaymentMethod.values) {
    if (method.title.toLowerCase() == value.toLowerCase()) {
      return method.localizedTitle(context);
    }
  }
  final card = RegExp(r'^Credit card ending in (\d+)$').firstMatch(value);
  return card == null ? value : context.l10n.shopCardEnding(card.group(1)!);
}

String localizedOrderAddress(BuildContext context, OrderModel order) {
  final city = order.shippingCity;
  final governorate = order.shippingGovernorate;
  if (city == null || governorate == null) return order.shippingAddress;
  final suffix = '$city, $governorate, Egypt';
  if (!order.shippingAddress.endsWith(suffix)) return order.shippingAddress;
  final street = order.shippingAddress.substring(
    0,
    order.shippingAddress.length - suffix.length,
  );
  return '$street${context.l10n.shopLocationEgypt(localizedPlaceName(context, city), localizedPlaceName(context, governorate))}';
}

class OrderModel {
  const OrderModel({
    required this.id,
    required this.orderNumber,
    required this.date,
    required this.status,
    required this.items,
    required this.total,
    required this.shippingAddress,
    required this.paymentMethod,
    this.shippingCity,
    this.shippingGovernorate,
  });

  final String id;
  final String orderNumber;
  final String date;
  final OrderStatus status;
  final List<({Product product, int quantity})> items;
  final double total;
  final String shippingAddress;
  final String paymentMethod;
  final String? shippingCity;
  final String? shippingGovernorate;
}

final List<OrderModel> mockOrders = [
  OrderModel(
    id: 'ord-1048',
    orderNumber: '#GRX-2026-1048',
    date: 'Oct 15, 2026',
    status: OrderStatus.inTransit,
    total: 55899,
    shippingAddress: '12 Technology Street, Apt 4B, New Cairo, Egypt',
    paymentMethod: 'Cash on delivery',
    items: [(product: mockProducts[1], quantity: 1)],
  ),
  OrderModel(
    id: 'ord-1012',
    orderNumber: '#GRX-2026-1012',
    date: 'Oct 02, 2026',
    status: OrderStatus.delivered,
    total: 38999,
    shippingAddress: '12 Technology Street, Apt 4B, New Cairo, Egypt',
    paymentMethod: 'Credit card ending in 4242',
    items: [(product: mockProducts[8], quantity: 1)],
  ),
  OrderModel(
    id: 'ord-0985',
    orderNumber: '#GRX-2026-0985',
    date: 'Sep 21, 2026',
    status: OrderStatus.delivered,
    total: 79998,
    shippingAddress: 'Building 4, Smart Village, 6th of October, Giza',
    paymentMethod: 'Credit card ending in 4242',
    items: [(product: mockProducts[0], quantity: 2)],
  ),
];

enum _OrderFilter { all, active, delivered }

extension on _OrderFilter {
  String localizedLabel(BuildContext context) => switch (this) {
    _OrderFilter.all => context.l10n.shopAllOrders,
    _OrderFilter.active => context.l10n.shopActive,
    _OrderFilter.delivered => context.l10n.shopDelivered,
  };

  IconData get icon => switch (this) {
    _OrderFilter.all => Icons.receipt_long_outlined,
    _OrderFilter.active => Icons.local_shipping_outlined,
    _OrderFilter.delivered => Icons.check_circle_outline_rounded,
  };
}

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  _OrderFilter _filter = _OrderFilter.all;

  List<OrderModel> get _filteredOrders => mockOrders
      .where((order) {
        return switch (_filter) {
          _OrderFilter.active =>
            order.status == OrderStatus.inTransit ||
                order.status == OrderStatus.processing,
          _OrderFilter.delivered => order.status == OrderStatus.delivered,
          _OrderFilter.all => true,
        };
      })
      .toList(growable: false);

  int _countFor(_OrderFilter filter) => mockOrders.where((order) {
    return switch (filter) {
      _OrderFilter.active =>
        order.status == OrderStatus.inTransit ||
            order.status == OrderStatus.processing,
      _OrderFilter.delivered => order.status == OrderStatus.delivered,
      _OrderFilter.all => true,
    };
  }).length;

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final filteredOrders = _filteredOrders;
    return Scaffold(
      backgroundColor: colors.background,
      body: Column(
        children: [
          GradientHeader(title: context.l10n.shopMyOrders, height: 74),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final horizontal = constraints.maxWidth >= 700 ? 24.0 : 16.0;
                return SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(horizontal, 18, horizontal, 30),
                  child: GearixContentWidth(
                    maxWidth: 1040,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        GearixEntrance(
                          child: _OrderSummary(orders: mockOrders),
                        ),
                        const SizedBox(height: 20),
                        GearixSectionLabel(
                          title: context.l10n.shopOrderHistory,
                          subtitle: context.l10n.shopOrderHistoryBody,
                          icon: Icons.history_rounded,
                        ),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: _OrderFilter.values
                                .map(
                                  (filter) => Padding(
                                    padding: const EdgeInsetsDirectional.only(
                                      end: 8,
                                    ),
                                    child: _FilterChip(
                                      label: filter.localizedLabel(context),
                                      icon: filter.icon,
                                      count: _countFor(filter),
                                      selected: _filter == filter,
                                      onTap: () =>
                                          setState(() => _filter = filter),
                                    ),
                                  ),
                                )
                                .toList(growable: false),
                          ),
                        ),
                        const SizedBox(height: 16),
                        AnimatedSwitcher(
                          duration: reduceMotion
                              ? Duration.zero
                              : const Duration(milliseconds: 260),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          child: filteredOrders.isEmpty
                              ? EmptyState(
                                  key: ValueKey('empty-orders'),
                                  icon: Icons.receipt_long_outlined,
                                  title: context.l10n.shopNoOrders,
                                  message: context.l10n.shopNoOrdersBody,
                                )
                              : LayoutBuilder(
                                  key: ValueKey(_filter),
                                  builder: (context, innerConstraints) {
                                    final twoColumns =
                                        innerConstraints.maxWidth >= 760;
                                    final width = twoColumns
                                        ? (innerConstraints.maxWidth - 14) / 2
                                        : innerConstraints.maxWidth;
                                    return Wrap(
                                      spacing: 14,
                                      runSpacing: 14,
                                      children: List.generate(
                                        filteredOrders.length,
                                        (index) => SizedBox(
                                          width: width,
                                          child: GearixEntrance(
                                            delay: Duration(
                                              milliseconds: index * 55,
                                            ),
                                            child: _OrderCard(
                                              order: filteredOrders[index],
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderSummary extends StatelessWidget {
  const _OrderSummary({required this.orders});

  final List<OrderModel> orders;

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    final active = orders
        .where(
          (order) =>
              order.status == OrderStatus.processing ||
              order.status == OrderStatus.inTransit,
        )
        .length;
    final delivered = orders
        .where((order) => order.status == OrderStatus.delivered)
        .length;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: ShapeDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colors.primary.withValues(alpha: context.isDark ? .25 : .14),
            colors.card,
          ],
        ),
        shape: GearixCutBorder(
          radius: 16,
          cut: 22,
          side: BorderSide(color: colors.primary.withValues(alpha: .38)),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact =
              constraints.maxWidth <
              480 * MediaQuery.textScalerOf(context).scale(1);
          final summary = Row(
            children: [
              const GearixIconPanel(
                icon: Icons.inventory_2_outlined,
                size: 52,
                iconSize: 26,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.shopOrdersCount(orders.length),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      context.l10n.shopOrderStats(active, delivered),
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
          if (active == 0) return summary;
          final status = GearixStatusChip(
            label: context.l10n.shopOrdersOnWay(active),
            color: colors.accent,
            icon: Icons.local_shipping_outlined,
          );
          return compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [summary, const SizedBox(height: 12), status],
                )
              : Row(
                  children: [
                    Expanded(child: summary),
                    const SizedBox(width: 12),
                    status,
                  ],
                );
        },
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.icon,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return Semantics(
      button: true,
      selected: selected,
      label: context.l10n.shopFilterCount(label, count),
      child: InkWell(
        onTap: onTap,
        customBorder: const GearixCutBorder(radius: 10, cut: 10),
        child: AnimatedContainer(
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          decoration: ShapeDecoration(
            color: selected
                ? colors.accent.withValues(alpha: .14)
                : colors.card,
            shape: GearixCutBorder(
              radius: 10,
              cut: 10,
              side: BorderSide(
                color: selected ? colors.accent : colors.border,
                width: selected ? 1.4 : 1,
              ),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 17,
                color: selected ? colors.accent : colors.textSecondary,
              ),
              const SizedBox(width: 7),
              Text(
                label,
                style: TextStyle(
                  color: selected ? colors.accent : colors.textSecondary,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(width: 7),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: selected
                      ? colors.accent.withValues(alpha: .16)
                      : colors.subtleFill,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    color: selected ? colors.accent : colors.textSecondary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.order});

  final OrderModel order;

  void _open(BuildContext context) {
    Navigator.pushNamed(context, AppRoutes.orderDetails, arguments: order);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    final visibleItems = order.items.take(2).toList(growable: false);
    return Semantics(
      button: true,
      label:
          '${order.orderNumber}, ${order.status.localizedLabel(context)}, ${formatEgp(order.total, context: context)}',
      child: GearixSectionCard(
        onTap: () => _open(context),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        order.orderNumber,
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        context.l10n.shopOrderDateItems(
                          localizedOrderDate(context, order.date),
                          order.items.length,
                        ),
                        style: TextStyle(
                          color: colors.textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                GearixStatusChip(
                  label: order.status.localizedLabel(context),
                  color: order.status.color,
                  icon: order.status.icon,
                ),
              ],
            ),
            const SizedBox(height: 13),
            Divider(color: colors.border, height: 1),
            const SizedBox(height: 13),
            ...visibleItems.map(
              (item) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final compact =
                        constraints.maxWidth <
                        480 * MediaQuery.textScalerOf(context).scale(1);
                    final amount = Text(
                      formatEgp(
                        item.product.price * item.quantity,
                        context: context,
                      ),
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    );
                    return Row(
                      children: [
                        Hero(
                          tag: 'order-${order.id}-${item.product.id}',
                          child: SizedBox(
                            width: 58,
                            height: 58,
                            child: ProductArtwork(product: item.product),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.product.name,
                                textDirection: TextDirection.ltr,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: colors.textPrimary,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                  height: 1.25,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                context.l10n.shopQuantity(item.quantity),
                                style: TextStyle(
                                  color: colors.textSecondary,
                                  fontSize: 11.5,
                                ),
                              ),
                              if (compact) ...[
                                const SizedBox(height: 4),
                                amount,
                              ],
                            ],
                          ),
                        ),
                        if (!compact) ...[const SizedBox(width: 8), amount],
                      ],
                    );
                  },
                ),
              ),
            ),
            if (order.items.length > visibleItems.length)
              Text(
                context.l10n.shopMoreItems(
                  order.items.length - visibleItems.length,
                ),
                style: TextStyle(color: colors.textSecondary, fontSize: 11.5),
              ),
            Divider(color: colors.border, height: 20),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.l10n.shopOrderTotal,
                        style: TextStyle(
                          color: colors.textSecondary,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: .7,
                        ),
                      ),
                      Text(
                        formatEgp(order.total, context: context),
                        style: TextStyle(
                          color: colors.accent,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: Text(
                    context.l10n.shopViewDetails,
                    style: TextStyle(
                      color: colors.primary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 3),
                Icon(
                  Icons.arrow_forward_rounded,
                  color: colors.primary,
                  size: 18,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
