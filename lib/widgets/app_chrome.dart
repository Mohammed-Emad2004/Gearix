import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';

import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import '../theme/design_tokens.dart';
import '../theme/gearix_shapes.dart';
import 'cart_motion.dart';
import 'gearix_surface.dart';

class GradientHeader extends StatelessWidget {
  const GradientHeader({
    super.key,
    required this.title,
    this.leading,
    this.actions = const [],
    this.height = 92,
    this.curved = false,
  });

  final String title;
  final Widget? leading;
  final List<Widget> actions;
  final double height;
  final bool curved;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    final top = MediaQuery.paddingOf(context).top;
    final content = AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: gearix.surface,
        systemNavigationBarIconBrightness: context.isDark
            ? Brightness.light
            : Brightness.dark,
      ),
      child: ClipPath(
        clipper: const AngularBottomClipper(cut: 18),
        child: DecoratedBox(
          decoration: BoxDecoration(gradient: gearix.brandGradient),
          child: SizedBox(
            width: double.infinity,
            height: height + top,
            child: Padding(
              padding: EdgeInsets.only(top: top),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    child: Row(
                      children: [
                        SizedBox(
                          width: 64,
                          child:
                              leading ??
                              (Navigator.canPop(context)
                                  ? IconButton(
                                      tooltip: context.l10n.coreBack,
                                      onPressed: () =>
                                          Navigator.maybePop(context),
                                      icon: const Icon(
                                        Icons.arrow_back_ios_new_rounded,
                                        color: Colors.white,
                                      ),
                                    )
                                  : null),
                        ),
                        const Spacer(),
                        ...actions,
                        if (actions.isEmpty) const SizedBox(width: 64),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 70),
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'GearixSans',
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 0,
                    child: IgnorePointer(
                      child: Container(
                        height: 1.5,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              gearix.accent.withValues(alpha: 0),
                              gearix.accent.withValues(alpha: 0.55),
                              gearix.accent.withValues(alpha: 0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (!curved) return content;
    return content;
  }
}

class CurvedGradientBackdrop extends StatelessWidget {
  const CurvedGradientBackdrop({super.key, this.height = 208});

  final double height;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return ClipPath(
      clipper: const _WaveClipper(),
      child: DecoratedBox(
        decoration: BoxDecoration(gradient: gearix.brandGradient),
        child: SizedBox(width: double.infinity, height: height),
      ),
    );
  }
}

class _WaveClipper extends CustomClipper<Path> {
  const _WaveClipper();

  @override
  Path getClip(Size size) {
    return Path()
      ..lineTo(0, size.height * .78)
      ..cubicTo(
        size.width * .28,
        size.height * 1.04,
        size.width * .72,
        size.height * 1.04,
        size.width,
        size.height * .78,
      )
      ..lineTo(size.width, 0)
      ..close();
  }

  @override
  bool shouldReclip(covariant _WaveClipper oldClipper) => false;
}

class GradientButton extends StatefulWidget {
  const GradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.height = 48,
    this.expanded = true,
    this.loading = false,
    this.radius = 12,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final double height;
  final bool expanded;
  final bool loading;
  final double radius;

  @override
  State<GradientButton> createState() => _GradientButtonState();
}

class _GradientButtonState extends State<GradientButton> {
  bool _pressed = false;
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    final enabled = widget.onPressed != null && !widget.loading;
    final scale = _pressed && enabled && !context.reduceMotion
        ? GearixMotion.pressScale
        : 1.0;
    final button = MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: enabled ? (_) => setState(() => _hovered = true) : null,
      onExit: enabled
          ? (_) => setState(() {
              _hovered = false;
              _pressed = false;
            })
          : null,
      child: AnimatedScale(
        scale: scale,
        duration: GearixMotion.adaptive(context, GearixMotion.quick),
        curve: GearixMotion.entrance,
        child: Opacity(
          opacity: enabled || widget.loading ? 1 : .55,
          child: AnimatedContainer(
            duration: GearixMotion.adaptive(context, GearixMotion.hover),
            curve: GearixMotion.entrance,
            decoration: ShapeDecoration(
              gradient: gearix.buttonGradient,
              shape: GearixCutBorder(
                radius: widget.radius,
                cut: 14,
                side: BorderSide(
                  color: gearix.accent.withValues(alpha: _focused ? 1 : 0),
                  width: 2,
                ),
              ),
              shadows: [
                BoxShadow(
                  color: gearix.primary.withValues(
                    alpha: (_hovered || _focused) && enabled ? .32 : .18,
                  ),
                  blurRadius: _hovered || _focused ? 14 : 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: enabled ? widget.onPressed : null,
                onFocusChange: (value) => setState(() => _focused = value),
                onHighlightChanged: enabled
                    ? (value) => setState(() => _pressed = value)
                    : null,
                customBorder: GearixCutBorder(radius: widget.radius, cut: 14),
                child: SizedBox(
                  height: widget.height,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    child: Row(
                      mainAxisSize: widget.expanded
                          ? MainAxisSize.max
                          : MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (widget.loading || widget.icon != null) ...[
                          if (widget.loading)
                            Semantics(
                              label: context.l10n.coreLoading,
                              liveRegion: true,
                              child: SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  value: context.reduceMotion ? .72 : null,
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              ),
                            )
                          else
                            Icon(widget.icon, color: Colors.white, size: 20),
                          const SizedBox(width: 8),
                        ],
                        Flexible(
                          child: Text(
                            widget.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return widget.expanded
        ? SizedBox(width: double.infinity, child: button)
        : button;
  }
}

enum MainDestination { account, deals, home, cart, products }

class GearixBottomBar extends StatelessWidget {
  const GearixBottomBar({
    super.key,
    required this.current,
    required this.onSelected,
    this.cartCount = 0,
  });

  final MainDestination current;
  final ValueChanged<MainDestination> onSelected;
  final int cartCount;

  static List<({MainDestination destination, IconData icon, String label})>
  _items(BuildContext context) =>
      <({MainDestination destination, IconData icon, String label})>[
        (
          destination: MainDestination.account,
          icon: Icons.person_outline_rounded,
          label: context.l10n.coreAccount,
        ),
        (
          destination: MainDestination.deals,
          icon: Icons.local_offer_outlined,
          label: context.l10n.coreDeals,
        ),
        (
          destination: MainDestination.home,
          icon: Icons.home_rounded,
          label: context.l10n.coreHome,
        ),
        (
          destination: MainDestination.cart,
          icon: Icons.shopping_cart_outlined,
          label: context.l10n.coreCart,
        ),
        (
          destination: MainDestination.products,
          icon: Icons.grid_view_rounded,
          label: context.l10n.coreCatalog,
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    final isDark = context.isDark;

    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: gearix.surface,
          border: Border(top: BorderSide(color: gearix.border, width: 0.9)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.08),
              blurRadius: 14,
              offset: const Offset(0, -3),
            ),
          ],
        ),
        child: Align(
          alignment: Alignment.center,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: SizedBox(
              height: 66,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _items(context)
                    .map((item) {
                      final selected = current == item.destination;
                      final icon = Icon(
                        item.icon,
                        color: selected ? gearix.primary : gearix.textSecondary,
                        size: item.destination == MainDestination.home
                            ? 27
                            : 24,
                      );
                      return Expanded(
                        child: Semantics(
                          button: true,
                          selected: selected,
                          label: item.label,
                          child: InkResponse(
                            onTap: () => onSelected(item.destination),
                            containedInkWell: true,
                            highlightShape: BoxShape.rectangle,
                            child: AnimatedContainer(
                              duration: GearixMotion.adaptive(
                                context,
                                GearixMotion.standard,
                              ),
                              curve: GearixMotion.entrance,
                              margin: const EdgeInsets.symmetric(
                                horizontal: 2,
                                vertical: 4,
                              ),
                              decoration: ShapeDecoration(
                                gradient: isDark
                                    ? LinearGradient(
                                        colors: [
                                          gearix.primary.withValues(
                                            alpha: selected ? 0.22 : 0,
                                          ),
                                          gearix.accent.withValues(
                                            alpha: selected ? 0.08 : 0,
                                          ),
                                        ],
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                      )
                                    : LinearGradient(
                                        colors: [
                                          gearix.primary.withValues(
                                            alpha: selected ? 0.14 : 0,
                                          ),
                                          gearix.primary.withValues(
                                            alpha: selected ? 0.04 : 0,
                                          ),
                                        ],
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                      ),
                                shape: GearixCutBorder(
                                  radius: 10,
                                  cut: 10,
                                  side: BorderSide(
                                    color: gearix.primary.withValues(
                                      alpha: selected ? 0.35 : 0,
                                    ),
                                    width: 1,
                                  ),
                                ),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  AnimatedSlide(
                                    offset: context.reduceMotion || !selected
                                        ? Offset.zero
                                        : const Offset(0, -.055),
                                    duration: GearixMotion.adaptive(
                                      context,
                                      GearixMotion.quick,
                                    ),
                                    curve: GearixMotion.entrance,
                                    child: AnimatedScale(
                                      scale: selected ? 1.08 : 1,
                                      duration: GearixMotion.adaptive(
                                        context,
                                        GearixMotion.quick,
                                      ),
                                      curve: GearixMotion.entrance,
                                      child:
                                          item.destination ==
                                              MainDestination.cart
                                          ? CartMotionTarget(
                                              count: cartCount,
                                              priority: 10,
                                              compact: true,
                                              backgroundColor: gearix.accent,
                                              textColor: isDark
                                                  ? Colors.black
                                                  : Colors.white,
                                              child: icon,
                                            )
                                          : icon,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    item.label,
                                    maxLines: 1,
                                    style: TextStyle(
                                      color: selected
                                          ? gearix.primary
                                          : gearix.textSecondary,
                                      fontSize: 10.5,
                                      fontWeight: selected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      height: 1.1,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    })
                    .toList(growable: false),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: context.reduceMotion ? 1 : 0, end: 1),
      duration: GearixMotion.adaptive(context, GearixMotion.standard),
      curve: GearixMotion.entrance,
      builder: (context, progress, child) => Opacity(
        opacity: progress,
        child: Transform.translate(
          offset: Offset(0, 10 * (1 - progress)),
          child: child,
        ),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GearixIconTile(
                icon: icon,
                size: 90,
                iconSize: 44,
                cut: 22,
                radius: 12,
              ),
              const SizedBox(height: 20),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: gearix.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  color: gearix.textSecondary,
                  height: 1.4,
                ),
              ),
              if (action != null) ...[const SizedBox(height: 24), action!],
            ],
          ),
        ),
      ),
    );
  }
}

class SectionHeading extends StatelessWidget {
  const SectionHeading({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: gearix.textPrimary,
            ),
          ),
        ),
        if (actionLabel != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              foregroundColor: gearix.primary,
              textStyle: const TextStyle(fontWeight: FontWeight.w600),
            ),
            child: Text(actionLabel!),
          ),
      ],
    );
  }
}

/// Centers content on wide windows while preserving edge-to-edge phone layouts.
class AdaptiveContent extends StatelessWidget {
  const AdaptiveContent({
    super.key,
    required this.child,
    this.maxWidth = GearixBreakpoints.maxContent,
    this.padding,
  });

  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding:
              padding ??
              EdgeInsets.symmetric(horizontal: context.adaptivePagePadding),
          child: child,
        ),
      ),
    );
  }
}

/// Lightweight native loading placeholder with a reduced-motion fallback.
class GearixSkeleton extends StatefulWidget {
  const GearixSkeleton({
    super.key,
    this.width,
    required this.height,
    this.borderRadius = GearixRadius.medium,
  });

  final double? width;
  final double height;
  final double borderRadius;

  @override
  State<GearixSkeleton> createState() => _GearixSkeletonState();
}

class _GearixSkeletonState extends State<GearixSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final phase = context.reduceMotion ? 0.35 : _controller.value;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            gradient: LinearGradient(
              begin: Alignment(-1.5 + phase * 3, 0),
              end: Alignment(-0.5 + phase * 3, 0),
              colors: [
                gearix.subtleFill,
                gearix.border.withValues(alpha: 0.72),
                gearix.subtleFill,
              ],
            ),
          ),
        );
      },
    );
  }
}
