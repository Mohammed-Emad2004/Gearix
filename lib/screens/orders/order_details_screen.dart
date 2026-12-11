import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';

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
    final timeline = _timelineFor(context, currentOrder);
    return Scaffold(
      backgroundColor: colors.background,
      body: Column(
        children: [
          GradientHeader(
            title: context.l10n.shopOrderDetails,
            height: 74,
            actions: [
              IconButton(
                tooltip: context.l10n.shopCopyOrderNumber,
                onPressed: () {
                  Clipboard.setData(
                    ClipboardData(text: currentOrder.orderNumber),
                  );
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(context.l10n.shopOrderNumberCopied),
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
                              GearixSectionLabel(
                                title: context.l10n.shopTrackingTimeline,
                                subtitle: context.l10n.shopTrackingTimelineBody,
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
                              GearixSectionLabel(
                                title: context.l10n.shopItemsInOrder,
                                icon: Icons.inventory_2_outlined,
                              ),
                              GearixSectionCard(
                                child: _OrderItems(order: currentOrder),
                              ),
                              const SizedBox(height: 18),
                              GearixSectionLabel(
                                title: context.l10n.shopDeliveryPayment,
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
                          label: Text(context.l10n.shopOrderHelp),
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

List<_TimelineStep> _timelineFor(BuildContext context, OrderModel order) {
  final isProcessing = order.status == OrderStatus.processing;
  final isMoving = order.status == OrderStatus.inTransit;
  final isDelivered = order.status == OrderStatus.delivered;
  final isCancelled = order.status == OrderStatus.cancelled;
  if (isCancelled) {
    return [
      _TimelineStep(
        title: context.l10n.shopOrderPlaced,
        detail: localizedOrderDate(context, order.date),
        complete: true,
      ),
      _TimelineStep(
        title: context.l10n.shopOrderCancelled,
        detail: context.l10n.shopOrderCancelledBody,
        complete: true,
        error: true,
      ),
    ];
  }
  return [
    _TimelineStep(
      title: context.l10n.shopOrderPlaced,
      detail: localizedOrderDate(context, order.date),
      complete: true,
    ),
    _TimelineStep(
      title: context.l10n.shopPaymentConfirmed,
      detail: context.l10n.shopPaymentVerified,
      complete: true,
    ),
    _TimelineStep(
      title: context.l10n.shopPreparedShipment,
      detail: isProcessing
          ? context.l10n.shopItemsPreparing
          : context.l10n.shopPackedGearix,
      complete: !isProcessing,
    ),
    _TimelineStep(
      title: context.l10n.shopTransit,
      detail: isMoving
          ? context.l10n.shopPackageMoving
          : isDelivered
          ? context.l10n.shopCompleted
          : context.l10n.shopWaitingCourier,
      complete: isMoving || isDelivered,
      active: isMoving,
    ),
    _TimelineStep(
      title: context.l10n.shopDelivered,
      detail: isDelivered
          ? context.l10n.shopPackageDelivered
          : context.l10n.shopArrivalNotification,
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
                label: order.status.localizedLabel(context),
                color: order.status.color,
                icon: order.status.icon,
              ),
              const SizedBox(height: 8),
              Text(
                formatEgp(order.total, context: context),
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
                      textDirection: TextDirection.ltr,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      context.l10n.shopPlacedDateItems(
                        localizedOrderDate(context, order.date),
                        order.items.length,
                      ),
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
            LayoutBuilder(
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
                    color: colors.accent,
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                );
                return Row(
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
                            textDirection: TextDirection.ltr,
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
                            context.l10n.shopQuantity(item.quantity),
                            style: TextStyle(
                              color: colors.textSecondary,
                              fontSize: 11.5,
                            ),
                          ),
                          if (compact) ...[const SizedBox(height: 5), amount],
                        ],
                      ),
                    ),
                    if (!compact) ...[const SizedBox(width: 8), amount],
                  ],
                );
              },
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
          label: context.l10n.shopShippingAddressLower,
          value: localizedOrderAddress(context, order),
        ),
        Divider(color: colors.border, height: 24),
        _DetailRow(
          icon: Icons.credit_card_outlined,
          label: context.l10n.shopPaymentMethodLower,
          value: localizedOrderPayment(context, order.paymentMethod),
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
                context.l10n.shopTotalPaid,
                style: TextStyle(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                formatEgp(order.total, context: context),
                textAlign: TextAlign.end,
                style: TextStyle(
                  color: colors.accent,
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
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
