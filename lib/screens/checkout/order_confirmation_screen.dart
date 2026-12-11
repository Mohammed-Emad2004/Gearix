import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';

import '../../navigation/app_routes.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';
import '../../theme/gearix_shapes.dart';
import '../../widgets/app_chrome.dart';
import '../../widgets/catalog/catalog_formatters.dart';
import '../../widgets/catalog/product_artwork.dart';
import '../orders/orders_screen.dart';

class OrderConfirmationScreen extends StatefulWidget {
  const OrderConfirmationScreen({super.key, this.order, this.total});

  final OrderModel? order;
  final double? total;

  @override
  State<OrderConfirmationScreen> createState() =>
      _OrderConfirmationScreenState();
}

class _OrderConfirmationScreenState extends State<OrderConfirmationScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: GearixMotion.expressive,
  );
  bool _animationStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _controller.value = 1;
      _animationStarted = true;
      return;
    }
    if (_animationStarted) return;
    _animationStarted = true;
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    final effectiveTotal = widget.order?.total ?? widget.total ?? 0.0;
    final orderNumber = widget.order?.orderNumber ?? '#GRX-2026-1048';
    final address = widget.order == null
        ? '12 Technology Street, Apt 14, New Cairo, Egypt'
        : localizedOrderAddress(context, widget.order!);
    final payment = widget.order == null
        ? context.l10n.shopCashDelivery
        : localizedOrderPayment(context, widget.order!.paymentMethod);

    return Scaffold(
      backgroundColor: gearix.background,
      body: Column(
        children: [
          GradientHeader(title: context.l10n.shopOrderConfirmed, height: 74),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 880;
                final horizontalPadding = constraints.maxWidth < 380
                    ? 14.0
                    : 20.0;
                final details = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _OrderOverviewCard(
                      total: effectiveTotal,
                      payment: payment,
                      address: address,
                    ),
                    if (widget.order != null &&
                        widget.order!.items.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      _PurchasedItemsCard(order: widget.order!),
                    ],
                  ],
                );
                final actions = _ConfirmationActions(orderNumber: orderNumber);

                return Scrollbar(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      horizontalPadding,
                      24,
                      horizontalPadding,
                      38,
                    ),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1100),
                        child: Column(
                          children: [
                            _SuccessHero(
                              animation: _controller,
                              orderNumber: orderNumber,
                            ),
                            const SizedBox(height: 24),
                            const _FulfillmentProgress(),
                            const SizedBox(height: 20),
                            if (wide)
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: details),
                                  const SizedBox(width: 24),
                                  SizedBox(width: 330, child: actions),
                                ],
                              )
                            else ...[
                              details,
                              const SizedBox(height: 20),
                              actions,
                            ],
                          ],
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
    );
  }
}

class _SuccessHero extends StatelessWidget {
  const _SuccessHero({required this.animation, required this.orderNumber});

  final Animation<double> animation;
  final String orderNumber;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    final curved = animation.drive(
      CurveTween(curve: const Interval(0, .75, curve: GearixMotion.entrance)),
    );
    return Semantics(
      liveRegion: true,
      label: context.l10n.shopOrderConfirmedSemantic(orderNumber),
      child: Column(
        children: [
          RepaintBoundary(
            child: AnimatedBuilder(
              animation: animation,
              builder: (context, child) => SizedBox(
                width: 138,
                height: 138,
                child: CustomPaint(
                  painter: _CelebrationPainter(
                    progress: animation.value,
                    primary: gearix.accent,
                    success: gearix.success,
                  ),
                  child: Center(
                    child: Transform.scale(
                      scale: .65 + (.35 * curved.value),
                      child: Opacity(
                        opacity: animation.value.clamp(0, 1),
                        child: Container(
                          width: 96,
                          height: 96,
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              colors: [
                                gearix.success.withValues(alpha: .22),
                                gearix.success.withValues(alpha: .08),
                              ],
                            ),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: gearix.success.withValues(alpha: .38),
                              width: 2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: gearix.success.withValues(alpha: .2),
                                blurRadius: 30,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                          child: Icon(
                            Icons.check_rounded,
                            size: 54,
                            color: gearix.success,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            context.l10n.shopGearSecured,
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w900,
              color: gearix.textPrimary,
              letterSpacing: -.4,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 7),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: ShapeDecoration(
              color: gearix.accent.withValues(alpha: .1),
              shape: GearixCutBorder(
                radius: 10,
                cut: 10,
                side: BorderSide(color: gearix.accent.withValues(alpha: .24)),
              ),
            ),
            child: Text(
              orderNumber,
              textDirection: TextDirection.ltr,
              style: TextStyle(
                color: gearix.accent,
                fontWeight: FontWeight.w800,
                fontSize: 14,
                letterSpacing: .4,
              ),
            ),
          ),
          const SizedBox(height: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Text(
              context.l10n.shopGearSecuredBody,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: gearix.textSecondary,
                fontSize: 13.5,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FulfillmentProgress extends StatelessWidget {
  const _FulfillmentProgress();

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    final steps = [
      (Icons.check_circle_rounded, context.l10n.shopConfirmed),
      (Icons.memory_rounded, context.l10n.shopQualityCheck),
      (Icons.local_shipping_outlined, context.l10n.shopDispatch),
    ];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      decoration: ShapeDecoration(
        color: gearix.surface,
        shape: GearixCutBorder(
          radius: 12,
          cut: 14,
          side: BorderSide(color: gearix.border),
        ),
      ),
      child: Row(
        children: [
          for (int index = 0; index < steps.length; index++) ...[
            Expanded(
              child: Column(
                children: [
                  Icon(
                    steps[index].$1,
                    size: 21,
                    color: index == 0 ? gearix.success : gearix.textSecondary,
                  ),
                  const SizedBox(height: 5),
                  Text(
                    steps[index].$2,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: index == 0
                          ? gearix.textPrimary
                          : gearix.textSecondary,
                      fontSize: 11,
                      fontWeight: index == 0
                          ? FontWeight.w800
                          : FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            if (index < steps.length - 1)
              Expanded(child: Container(height: 1, color: gearix.border)),
          ],
        ],
      ),
    );
  }
}

class _OrderOverviewCard extends StatelessWidget {
  const _OrderOverviewCard({
    required this.total,
    required this.payment,
    required this.address,
  });

  final double total;
  final String payment;
  final String address;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: ShapeDecoration(
        gradient: gearix.cardGradient,
        shape: GearixCutBorder(
          radius: 14,
          cut: 18,
          side: BorderSide(color: gearix.border),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CardHeading(
            icon: Icons.receipt_long_rounded,
            title: context.l10n.shopOrderOverview,
          ),
          const Divider(height: 24),
          _DetailRow(
            label: context.l10n.shopTotalAmount,
            value: formatEgp(total, context: context),
            isEmphasized: true,
          ),
          const SizedBox(height: 10),
          _DetailRow(
            label: context.l10n.shopPaymentMethodLower,
            value: payment,
          ),
          const SizedBox(height: 10),
          _DetailRow(
            label: context.l10n.shopStatus,
            value: context.l10n.shopProcessing,
            valueColor: gearix.warning,
          ),
          const SizedBox(height: 10),
          _DetailRow(
            label: context.l10n.shopEstimatedDelivery,
            value: context.l10n.shopDeliveryEstimate,
            valueColor: gearix.accent,
          ),
          const Divider(height: 24),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.location_on_outlined, size: 18, color: gearix.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.shopDeliveryAddress,
                      style: TextStyle(
                        color: gearix.textSecondary,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: .8,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      address,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        fontWeight: FontWeight.w600,
                        color: gearix.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PurchasedItemsCard extends StatelessWidget {
  const _PurchasedItemsCard({required this.order});

  final OrderModel order;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: ShapeDecoration(
        color: gearix.card,
        shape: GearixCutBorder(
          radius: 14,
          cut: 18,
          side: BorderSide(color: gearix.border),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CardHeading(
            icon: Icons.inventory_2_outlined,
            title: context.l10n.shopPurchasedHardware,
            trailing: context.l10n.shopOrderLines(order.items.length),
          ),
          const SizedBox(height: 12),
          for (int index = 0; index < order.items.length; index++) ...[
            Row(
              children: [
                Container(
                  width: 52,
                  height: 46,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: gearix.subtleFill,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: ProductArtwork(product: order.items[index].product),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        order.items[index].product.name,
                        textDirection: TextDirection.ltr,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          height: 1.25,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        formatEgp(
                          order.items[index].product.price,
                          context: context,
                        ),
                        style: TextStyle(
                          color: gearix.accent,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: gearix.subtleFill,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '×${order.items[index].quantity}',
                    style: TextStyle(
                      color: gearix.textPrimary,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            if (index < order.items.length - 1) const Divider(height: 20),
          ],
        ],
      ),
    );
  }
}

class _ConfirmationActions extends StatelessWidget {
  const _ConfirmationActions({required this.orderNumber});

  final String orderNumber;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: ShapeDecoration(
        color: gearix.surface,
        shape: GearixCutBorder(
          radius: 14,
          cut: 18,
          side: BorderSide(color: gearix.border),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.mail_outline_rounded, color: gearix.accent, size: 19),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.l10n.shopEmailConfirmation,
                  style: TextStyle(
                    color: gearix.textSecondary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          GradientButton(
            label: context.l10n.shopTrackOrder,
            icon: Icons.local_shipping_outlined,
            onPressed: () =>
                Navigator.pushReplacementNamed(context, AppRoutes.orders),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
            ),
            onPressed: () => Navigator.pushNamedAndRemoveUntil(
              context,
              AppRoutes.home,
              (_) => false,
            ),
            icon: const Icon(Icons.storefront_outlined),
            label: Text(
              context.l10n.shopContinueShopping,
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            context.l10n.shopKeepOrder(orderNumber),
            textAlign: TextAlign.center,
            style: TextStyle(color: gearix.textSecondary, fontSize: 10.5),
          ),
        ],
      ),
    );
  }
}

class _CardHeading extends StatelessWidget {
  const _CardHeading({required this.icon, required this.title, this.trailing});

  final IconData icon;
  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: gearix.accent.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: gearix.accent, size: 19),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15,
              color: gearix.textPrimary,
            ),
          ),
        ),
        if (trailing != null)
          Text(
            trailing!,
            style: TextStyle(
              color: gearix.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.isEmphasized = false,
    this.valueColor,
  });

  final String label;
  final String value;
  final bool isEmphasized;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(color: gearix.textSecondary, fontSize: 13),
          ),
        ),
        const SizedBox(width: 14),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: isEmphasized ? 16 : 13,
              fontWeight: isEmphasized ? FontWeight.w900 : FontWeight.w700,
              color:
                  valueColor ??
                  (isEmphasized ? gearix.accent : gearix.textPrimary),
            ),
          ),
        ),
      ],
    );
  }
}

class _CelebrationPainter extends CustomPainter {
  const _CelebrationPainter({
    required this.progress,
    required this.primary,
    required this.success,
  });

  final double progress;
  final Color primary;
  final Color success;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final center = size.center(Offset.zero);
    final burst = Curves.easeOutCubic.transform(progress.clamp(0, 1));
    for (var index = 0; index < 12; index++) {
      final angle = (math.pi * 2 / 12) * index;
      final startRadius = 48 + (10 * burst);
      final endRadius = startRadius + (8 * burst);
      final paint = Paint()
        ..color = (index.isEven ? success : primary).withValues(
          alpha: (1 - (progress - .72).clamp(0, .28) / .28) * .85,
        )
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        center + Offset(math.cos(angle), math.sin(angle)) * startRadius,
        center + Offset(math.cos(angle), math.sin(angle)) * endRadius,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CelebrationPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.primary != primary ||
      oldDelegate.success != success;
}
