import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';
import '../../models/order_summary.dart';
import '../../navigation/app_routes.dart';
import '../../state/app_store.dart';
import '../../theme/app_theme.dart';
import '../../theme/gearix_shapes.dart';
import '../../widgets/app_chrome.dart';
import '../../widgets/gearix_account_ui.dart';
import 'order_presentation.dart';

class OrderDetailsScreen extends StatelessWidget {
  const OrderDetailsScreen({super.key, required this.store, this.selection});
  final AppStore store;
  final OrderSelection? selection;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final selected = selection;
      if (selected == null || selected.scope != store.orderScope) {
        return OrdersNotice(
          title: context.l10n.shopOrderDetails,
          signedOut: !store.isAuthenticated,
        );
      }
      return _details(context, selected.order);
    },
  );
  Widget _details(BuildContext context, OrderSummary currentOrder) {
    final colors = context.gearix;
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
                                child: _OrderItems(
                                  order: currentOrder,
                                  store: store,
                                ),
                              ),
                              const SizedBox(height: 18),
                              GearixSectionLabel(
                                title: context.l10n.shopDeliveryPayment,
                                icon: Icons.receipt_long_outlined,
                              ),
                              GearixSectionCard(
                                child: _FulfillmentDetails(order: currentOrder),
                              ),
                              if (store.checkout != null &&
                                  (currentOrder.paymentMode == 'Split' ||
                                      currentOrder.paymentMode == 'Snpl')) ...[
                                const SizedBox(height: 18),
                                GearixSectionLabel(
                                  title:
                                      Directionality.of(context) ==
                                          TextDirection.rtl
                                      ? 'خطة الدفع والأقساط'
                                      : 'Payment plan',
                                  icon: Icons.payments_outlined,
                                ),
                                _PaymentPlanSection(
                                  store: store,
                                  order: currentOrder,
                                ),
                              ],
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

class _PaymentPlanSection extends StatefulWidget {
  const _PaymentPlanSection({required this.store, required this.order});
  final AppStore store;
  final OrderSummary order;

  @override
  State<_PaymentPlanSection> createState() => _PaymentPlanSectionState();
}

class _PaymentPlanSectionState extends State<_PaymentPlanSection> {
  late Future<Map<String, dynamic>?> _request;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _request = widget.store.checkout!.paymentPlan(widget.order.id);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>?>(
    future: _request,
    builder: (context, snapshot) {
      final ar = Directionality.of(context) == TextDirection.rtl;
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      final plan = snapshot.data;
      if (snapshot.hasError || plan == null || plan['installments'] is! List) {
        return const SizedBox.shrink();
      }
      final installments = (plan['installments'] as List)
          .whereType<Map<String, dynamic>>()
          .toList();
      return GearixSectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${plan['mode']} • ${plan['status']}'),
            const SizedBox(height: 8),
            for (final item in installments)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${ar ? 'القسط' : 'Installment'} ${item['sequenceNumber']} • ${item['displayStatus']}',
                ),
                subtitle: Text(
                  '${(item['amountMinor'] as num) / 100} ${item['currency']}',
                ),
                trailing: item['canPay'] == true
                    ? FilledButton(
                        onPressed: _submitting
                            ? null
                            : () => _pay(item['installmentId'] as String),
                        child: Text(ar ? 'ادفع الآن' : 'Pay now'),
                      )
                    : null,
              ),
            if (_submitting) const LinearProgressIndicator(),
          ],
        ),
      );
    },
  );

  Future<void> _pay(String installmentId) async {
    final owner = widget.store.authenticatedEmail;
    final repository = widget.store.checkout;
    if (owner == null || repository == null || !widget.store.isAuthenticated) {
      return;
    }
    setState(() => _submitting = true);
    try {
      bool sameOwner() =>
          mounted &&
          widget.store.isAuthenticated &&
          widget.store.authenticatedEmail == owner;
      final url = await repository.payPlanInstallment(
        owner,
        sameOwner,
        widget.order.id,
        installmentId,
      );
      if (sameOwner()) repository.open(url);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              Directionality.of(context) == TextDirection.rtl
                  ? 'تعذر بدء الدفع. تحقق من حالة القسط ثم أعد المحاولة.'
                  : 'Payment could not start. Check the installment status before retrying.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }
}

List<_TimelineStep> _timelineFor(BuildContext context, OrderSummary order) {
  return [
    _TimelineStep(
      title: context.l10n.shopOrderPlaced,
      detail: order.dateLabel(context),
      complete: true,
    ),
    _TimelineStep(
      title: order.status.localizedLabel(context),
      detail: order.paymentLabel(context),
      complete: true,
      active: order.status.active,
      error:
          order.status == Fulfillment.cancelled ||
          order.status == Fulfillment.expired,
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

  final OrderSummary order;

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
                order.money(context, order.total),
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
                        order.dateLabel(context),
                        order.quantity,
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
  const _OrderItems({required this.order, required this.store});
  final AppStore store;

  final OrderSummary order;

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
                  order.money(context, item.lineTotal),
                  style: TextStyle(
                    color: colors.accent,
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                );
                return Row(
                  children: [
                    Hero(
                      tag: 'order-${order.id}-${item.productId}',
                      child: SizedBox(
                        width: 68,
                        height: 68,
                        child: OrderArtwork(store: store, item: item),
                      ),
                    ),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.productName.isEmpty
                                ? context.l10n.catUnavailable
                                : item.productName,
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
                            context.l10n.shopQuantityPrice(
                              item.quantity,
                              order.money(context, item.unitPrice),
                            ),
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

  final OrderSummary order;

  @override
  Widget build(BuildContext context) {
    final colors = context.gearix;
    return Column(
      children: [
        _DetailRow(
          icon: Icons.location_on_outlined,
          label: context.l10n.shopShippingAddressLower,
          value: order.address.isEmpty
              ? context.l10n.catUnavailable
              : order.address,
        ),
        Divider(color: colors.border, height: 24),
        _DetailRow(
          icon: Icons.payments_outlined,
          label: context.l10n.ordersPayment,
          value: order.paymentLabel(context),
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
                context.l10n.shopOrderTotal,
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
                order.money(context, order.total),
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
