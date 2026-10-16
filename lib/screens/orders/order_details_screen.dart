import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../navigation/app_routes.dart';
import '../../theme/app_theme.dart';
import '../../theme/gearix_shapes.dart';
import '../../widgets/app_chrome.dart';
import '../../widgets/catalog/catalog_formatters.dart';
import '../../widgets/catalog/product_artwork.dart';
import '../../widgets/gearix_account_ui.dart';
import 'orders_screen.dart';

class OrderDetailsScreen extends StatelessWidget {
  const OrderDetailsScreen({super.key, this.order});

  final OrderModel? order;

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    final currentOrder = order ?? mockOrders.first;
    final timeline = _timelineFor(currentOrder);
    return Scaffold(
      backgroundColor: colors.background,
      body: Column(
        children: [
          GradientHeader(
            title: 'Order Details',
            height: 74,
            actions: [
              IconButton(
                tooltip: 'Copy order number',
                onPressed: () {
                  Clipboard.setData(
                    ClipboardData(text: currentOrder.orderNumber),
                  );
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Order number copied'),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                },
                color: Colors.white,
                icon: const Icon(Icons.copy_rounded, size: 20),
              ),
            ],
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final horizontal = constraints.maxWidth >= 700 ? 24.0 : 16.0;
                return SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(horizontal, 18, horizontal, 32),
                  child: GearixContentWidth(
                    maxWidth: 1040,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        GearixEntrance(child: _OrderHero(order: currentOrder)),
                        const SizedBox(height: 20),
                        GearixResponsiveSplit(
                          breakpoint: 760,
                          primaryFlex: 4,
                          secondaryFlex: 5,
                          primary: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const GearixSectionLabel(
                                title: 'Tracking timeline',
                                subtitle:
                                    'The latest order milestones appear here.',
                                icon: Icons.route_outlined,
                              ),
                              GearixSectionCard(
                                child: _OrderTimeline(steps: timeline),
                              ),
                            ],
                          ),
                          secondary: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const GearixSectionLabel(
                                title: 'Items in this order',
                                icon: Icons.inventory_2_outlined,
                              ),
                              GearixSectionCard(
                                child: _OrderItems(order: currentOrder),
                              ),
                              const SizedBox(height: 18),
                              const GearixSectionLabel(
                                title: 'Delivery & payment',
                                icon: Icons.receipt_long_outlined,
                              ),
                              GearixSectionCard(
                                child: _FulfillmentDetails(order: currentOrder),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        OutlinedButton.icon(
                          onPressed: () =>
                              Navigator.pushNamed(context, AppRoutes.contact),
                          icon: const Icon(
                            Icons.support_agent_rounded,
                            size: 19,
                          ),
                          label: const Text('Need help with this order?'),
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

List<_TimelineStep> _timelineFor(OrderModel order) {
  final isProcessing = order.status == OrderStatus.processing;
  final isMoving = order.status == OrderStatus.inTransit;
  final isDelivered = order.status == OrderStatus.delivered;
  final isCancelled = order.status == OrderStatus.cancelled;
  if (isCancelled) {
    return [
      _TimelineStep(title: 'Order placed', detail: order.date, complete: true),
      const _TimelineStep(
        title: 'Order cancelled',
        detail: 'This order will not be fulfilled',
        complete: true,
        error: true,
      ),
    ];
  }
  return [
    _TimelineStep(title: 'Order placed', detail: order.date, complete: true),
    const _TimelineStep(
      title: 'Payment confirmed',
      detail: 'Payment details verified',
      complete: true,
    ),
    _TimelineStep(
      title: 'Prepared for shipment',
      detail: isProcessing
          ? 'Your items are being prepared'
          : 'Packed by Gearix',
      complete: !isProcessing,
    ),
    _TimelineStep(
      title: 'In transit',
      detail: isMoving
          ? 'Your package is moving through the delivery network'
          : isDelivered
          ? 'Completed'
          : 'Waiting for courier pickup',
      complete: isMoving || isDelivered,
      active: isMoving,
    ),
    _TimelineStep(
      title: 'Delivered',
      detail: isDelivered
          ? 'Package delivered successfully'
          : 'We will notify you when it arrives',
      complete: isDelivered,
      active: isDelivered,
    ),
  ];
}

class _TimelineStep {
  const _TimelineStep({
    required this.title,
    required this.detail,
    required this.complete,
    this.active = false,
    this.error = false,
  });

  final String title;
  final String detail;
  final bool complete;
  final bool active;
  final bool error;
}

class _OrderHero extends StatelessWidget {
  const _OrderHero({required this.order});

  final OrderModel order;

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: ShapeDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            order.status.color.withValues(alpha: context.isDark ? .23 : .12),
            colors.card,
            colors.primary.withValues(alpha: .06),
          ],
        ),
        shape: GearixCutBorder(
          radius: 16,
          cut: 22,
          side: BorderSide(color: order.status.color.withValues(alpha: .42)),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 430;
          final summary = Column(
            crossAxisAlignment: compact
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.end,
            children: [
              GearixStatusChip(
                label: order.status.label,
                color: order.status.color,
                icon: order.status.icon,
              ),
              const SizedBox(height: 8),
              Text(
                formatEgp(order.total),
                style: TextStyle(
                  color: colors.accent,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          );
          final identity = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              GearixIconPanel(
                icon: order.status.icon,
                color: order.status.color,
                size: 50,
                iconSize: 25,
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      order.orderNumber,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Placed ${order.date}  •  ${order.items.length} ${order.items.length == 1 ? 'item' : 'items'}',
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [identity, const SizedBox(height: 14), summary],
            );
          }
          return Row(
            children: [
              Expanded(child: identity),
              const SizedBox(width: 16),
              summary,
            ],
          );
        },
      ),
    );
  }
}

class _OrderTimeline extends StatelessWidget {
  const _OrderTimeline({required this.steps});

  final List<_TimelineStep> steps;

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    return Column(
      children: List.generate(steps.length, (index) {
        final step = steps[index];
        final isLast = index == steps.length - 1;
        final markerColor = step.error
            ? colors.error
            : step.complete
            ? colors.accent
            : colors.border;
        return GearixEntrance(
          delay: Duration(milliseconds: index * 55),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                children: [
                  AnimatedContainer(
                    duration:
                        (MediaQuery.maybeOf(context)?.disableAnimations ??
                            false)
                        ? Duration.zero
                        : const Duration(milliseconds: 280),
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: step.complete ? markerColor : colors.subtleFill,
                      shape: BoxShape.circle,
                      border: Border.all(color: markerColor, width: 2),
                      boxShadow: step.active
                          ? [
                              BoxShadow(
                                color: markerColor.withValues(alpha: .28),
                                blurRadius: 12,
                                spreadRadius: 2,
                              ),
                            ]
                          : null,
                    ),
                    child: Icon(
                      step.error
                          ? Icons.close_rounded
                          : step.complete
                          ? Icons.check_rounded
                          : Icons.circle_outlined,
                      size: 15,
                      color: step.complete ? Colors.white : colors.border,
                    ),
                  ),
                  if (!isLast)
                    Container(
                      width: 2,
                      height: 46,
                      color: step.complete ? markerColor : colors.border,
                    ),
                ],
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 1, bottom: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        step.title,
                        style: TextStyle(
                          color: step.complete
                              ? colors.textPrimary
                              : colors.textSecondary,
                          fontSize: 13.5,
                          fontWeight: step.complete
                              ? FontWeight.w800
                              : FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        step.detail,
                        style: TextStyle(
                          color: colors.textSecondary,
                          fontSize: 11.5,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

class _OrderItems extends StatelessWidget {
  const _OrderItems({required this.order});

  final OrderModel order;

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    return Column(
      children: List.generate(order.items.length, (index) {
        final item = order.items[index];
        return Column(
          children: [
            Row(
              children: [
                Hero(
                  tag: 'order-${order.id}-${item.product.id}',
                  child: SizedBox(
                    width: 68,
                    height: 68,
                    child: ProductArtwork(product: item.product),
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.product.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        'Quantity ${item.quantity}',
                        style: TextStyle(
                          color: colors.textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  formatEgp(item.product.price * item.quantity),
                  style: TextStyle(
                    color: colors.accent,
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
              ],
            ),
            if (index != order.items.length - 1)
              Divider(color: colors.border, height: 22),
          ],
        );
      }),
    );
  }
}

class _FulfillmentDetails extends StatelessWidget {
  const _FulfillmentDetails({required this.order});

  final OrderModel order;

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    return Column(
      children: [
        _DetailRow(
          icon: Icons.location_on_outlined,
          label: 'Shipping address',
          value: order.shippingAddress,
        ),
        Divider(color: colors.border, height: 24),
        _DetailRow(
          icon: Icons.credit_card_outlined,
          label: 'Payment method',
          value: order.paymentMethod,
        ),
        Divider(color: colors.border, height: 24),
        Row(
          children: [
            const GearixIconPanel(
              icon: Icons.payments_outlined,
              size: 40,
              iconSize: 20,
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Text(
                'Total paid',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                ),
              ),
            ),
            Text(
              formatEgp(order.total),
              style: TextStyle(
                color: colors.accent,
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GearixIconPanel(icon: icon, size: 40, iconSize: 20),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: colors.textSecondary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                value,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
