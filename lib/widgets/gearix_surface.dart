import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/design_tokens.dart';
import '../theme/gearix_shapes.dart';

/// A premium Gearix surface panel.
///
/// Renders a chamfered, hairline-bordered card with an optional brushed
/// gradient fill and a subtle cyan "power rail" accent along the top edge.
class GearixCard extends StatelessWidget {
  const GearixCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 12,
    this.cut = 14,
    this.cutTopRight = true,
    this.cutBottomLeft = false,
    this.gradient = true,
    this.accentEdge = true,
    this.onTap,
    this.color,
    this.borderColor,
    this.shadows,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final double cut;
  final bool cutTopRight;
  final bool cutBottomLeft;
  final bool gradient;
  final bool accentEdge;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;
  final List<BoxShadow>? shadows;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    final isDark = context.isDark;

    final shape = GearixCutBorder(
      radius: radius,
      cut: cut,
      cutTopRight: cutTopRight,
      cutBottomLeft: cutBottomLeft,
      side: BorderSide(color: borderColor ?? gearix.border, width: 1),
    );

    Widget content = Padding(padding: padding, child: child);

    if (accentEdge) {
      content = Stack(
        children: [
          Padding(
            padding: EdgeInsets.only(top: padding.vertical / 2),
            child: content,
          ),
          Positioned(
            left: 0,
            right: cut,
            top: 0,
            child: IgnorePointer(
              child: Container(
                height: 1.5,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      gearix.accent.withValues(alpha: isDark ? 0.9 : 0.7),
                      gearix.accent.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    content = ClipPath(
      clipper: ShapeBorderClipper(shape: shape),
      child: content,
    );

    if (onTap != null) {
      content = Material(
        type: MaterialType.transparency,
        child: InkWell(onTap: onTap, customBorder: shape, child: content),
      );
    }

    final surface = DecoratedBox(
      decoration: ShapeDecoration(
        shape: shape,
        color: gradient ? null : (color ?? gearix.card),
        gradient: gradient ? gearix.cardGradient : null,
        shadows:
            shadows ??
            [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.06),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
      ),
      child: content,
    );
    return onTap == null
        ? surface
        : _InteractiveCardScale(shape: shape, child: surface);
  }
}

class _InteractiveCardScale extends StatefulWidget {
  const _InteractiveCardScale({required this.child, required this.shape});

  final Widget child;
  final GearixCutBorder shape;

  @override
  State<_InteractiveCardScale> createState() => _InteractiveCardScaleState();
}

class _InteractiveCardScaleState extends State<_InteractiveCardScale> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final scale = _pressed && !context.reduceMotion
        ? GearixMotion.pressScale
        : 1.0;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (value) => setState(() => _focused = value),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: Listener(
          onPointerDown: (_) => setState(() => _pressed = true),
          onPointerUp: (_) => setState(() => _pressed = false),
          onPointerCancel: (_) => setState(() => _pressed = false),
          child: AnimatedContainer(
            duration: GearixMotion.adaptive(context, GearixMotion.hover),
            curve: GearixMotion.entrance,
            transform: Matrix4.translationValues(
              0,
              _hovered && !context.reduceMotion ? -GearixMotion.hoverLift : 0,
              0,
            ),
            foregroundDecoration: ShapeDecoration(
              shape: widget.shape.copyWith(
                side: BorderSide(
                  color: context.gearix.accent.withValues(
                    alpha: _focused
                        ? .95
                        : _hovered
                        ? .45
                        : 0,
                  ),
                  width: _focused ? 2 : 1,
                ),
              ),
            ),
            child: AnimatedScale(
              scale: scale,
              duration: GearixMotion.adaptive(context, GearixMotion.quick),
              curve: GearixMotion.entrance,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// An angular icon container used for empty states, categories and legends.
class GearixIconTile extends StatelessWidget {
  const GearixIconTile({
    super.key,
    required this.icon,
    this.size = 44,
    this.iconSize = 22,
    this.color,
    this.background,
    this.cut = 12,
    this.radius = 6,
  });

  final IconData icon;
  final double size;
  final double iconSize;
  final Color? color;
  final Color? background;
  final double cut;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    final tint = color ?? gearix.primary;
    final shape = GearixCutBorder(
      radius: radius,
      cut: cut,
      side: BorderSide(color: tint.withValues(alpha: 0.35), width: 1),
    );
    return Container(
      width: size,
      height: size,
      decoration: ShapeDecoration(
        shape: shape,
        color: background ?? tint.withValues(alpha: 0.12),
      ),
      child: Center(
        child: Icon(icon, color: tint, size: iconSize),
      ),
    );
  }
}
