import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';

import '../theme/app_theme.dart';
import '../theme/design_tokens.dart';
import 'app_chrome.dart';
import 'gearix_motion.dart';

// ─────────────────────────────────────────────────────────────────────────────
// GearixLoader — branded minimal spinner
// ─────────────────────────────────────────────────────────────────────────────

class GearixLoader extends StatefulWidget {
  const GearixLoader({
    super.key,
    this.size = 32,
    this.strokeWidth = 2.5,
    this.color,
  });

  final double size;
  final double strokeWidth;
  final Color? color;

  @override
  State<GearixLoader> createState() => _GearixLoaderState();
}

class _GearixLoaderState extends State<GearixLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _ctrl.stop();
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? context.gearix.primary;
    return Semantics(
      label: context.l10n.coreLoading,
      liveRegion: true,
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (context, child) => CustomPaint(
            size: Size(widget.size, widget.size),
            painter: _GearixLoaderPainter(
              progress: context.reduceMotion ? .35 : _ctrl.value,
              color: color,
              strokeWidth: widget.strokeWidth,
            ),
          ),
        ),
      ),
    );
  }
}

class _GearixLoaderPainter extends CustomPainter {
  const _GearixLoaderPainter({
    required this.progress,
    required this.color,
    required this.strokeWidth,
  });

  final double progress;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final radius = (size.shortestSide - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: Offset(cx, cy), radius: radius);

    final rotate = progress * 2 * math.pi;
    final sweep = (0.65 + 0.3 * math.sin(progress * math.pi * 2)) * math.pi;

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, rotate, sweep, false, paint);

    // Dim trail
    final trailPaint = Paint()
      ..color = color.withValues(alpha: 0.18)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth * 0.6;
    canvas.drawArc(
      rect,
      rotate + sweep,
      math.pi * 2 - sweep,
      false,
      trailPaint,
    );
  }

  @override
  bool shouldRepaint(_GearixLoaderPainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.strokeWidth != strokeWidth;
}

// ─────────────────────────────────────────────────────────────────────────────
// GearixShimmer — shimmer effect for skeleton widgets
// ─────────────────────────────────────────────────────────────────────────────

class GearixShimmer extends StatefulWidget {
  const GearixShimmer({super.key, required this.child});

  final Widget child;

  @override
  State<GearixShimmer> createState() => _GearixShimmerState();
}

class _GearixShimmerState extends State<GearixShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _anim = Tween<double>(
      begin: -2,
      end: 2,
    ).chain(CurveTween(curve: Curves.easeInOut)).animate(_ctrl);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _ctrl.stop();
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) {
      return widget.child;
    }

    final isDark = context.isDark;
    final baseColor = isDark
        ? const Color(0xFF1A2540)
        : const Color(0xFFE8EDF4);
    final highlightColor = isDark
        ? const Color(0xFF243058)
        : const Color(0xFFF4F7FB);

    return AnimatedBuilder(
      animation: _anim,
      builder: (_, child) => ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (bounds) {
          return LinearGradient(
            begin: Alignment(_anim.value - 1, 0),
            end: Alignment(_anim.value + 1, 0),
            colors: [baseColor, highlightColor, baseColor],
          ).createShader(bounds);
        },
        child: child,
      ),
      child: widget.child,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// GearixSkeleton — single shimmer block
// ─────────────────────────────────────────────────────────────────────────────

class GearixSkeleton extends StatelessWidget {
  const GearixSkeleton({
    super.key,
    required this.width,
    required this.height,
    this.radius = 8,
  });

  const GearixSkeleton.text({
    super.key,
    this.width = double.infinity,
    this.height = 14,
    this.radius = 4,
  });

  const GearixSkeleton.circle({super.key, required double size})
    : width = size,
      height = size,
      radius = 999;

  final double width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1A2540) : const Color(0xFFE8EDF4),
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Product card skeleton
// ─────────────────────────────────────────────────────────────────────────────

class ProductCardSkeleton extends StatelessWidget {
  const ProductCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;
    final cardColor = isDark ? const Color(0xFF151E2E) : Colors.white;

    return GearixShimmer(
      child: Container(
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image area
            ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(14),
              ),
              child: GearixSkeleton(
                width: double.infinity,
                height: 140,
                radius: 0,
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const GearixSkeleton.text(width: 100, height: 11),
                  const SizedBox(height: 6),
                  const GearixSkeleton.text(),
                  const SizedBox(height: 4),
                  const GearixSkeleton.text(width: 140),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const GearixSkeleton.text(width: 60, height: 16),
                      const Spacer(),
                      GearixSkeleton(width: 36, height: 36, radius: 10),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Product details skeleton
// ─────────────────────────────────────────────────────────────────────────────

class ProductDetailsSkeleton extends StatelessWidget {
  const ProductDetailsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return GearixShimmer(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image
            GearixSkeleton(width: double.infinity, height: 280, radius: 16),
            const SizedBox(height: 20),
            // Title
            const GearixSkeleton.text(height: 22),
            const SizedBox(height: 8),
            const GearixSkeleton.text(width: 200, height: 18),
            const SizedBox(height: 14),
            // Rating row
            Row(
              children: [
                ...List.generate(
                  5,
                  (i) => Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: GearixSkeleton(width: 16, height: 16, radius: 4),
                  ),
                ),
                const SizedBox(width: 8),
                const GearixSkeleton.text(width: 80),
              ],
            ),
            const SizedBox(height: 20),
            // Price
            const GearixSkeleton.text(width: 120, height: 28),
            const SizedBox(height: 20),
            // Spec lines
            ...List.generate(
              4,
              (i) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    GearixSkeleton(width: 100, height: 14, radius: 4),
                    const Spacer(),
                    GearixSkeleton(width: 140, height: 14, radius: 4),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            GearixSkeleton(width: double.infinity, height: 48, radius: 12),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Cart skeleton
// ─────────────────────────────────────────────────────────────────────────────

class CartSkeleton extends StatelessWidget {
  const CartSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return GearixShimmer(
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: 3,
        separatorBuilder: (context, index) => const SizedBox(height: 12),
        itemBuilder: (context, index) => _CartItemSkeleton(),
      ),
    );
  }
}

class _CartItemSkeleton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF151E2E) : Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          GearixSkeleton(width: 72, height: 72, radius: 10),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const GearixSkeleton.text(),
                const SizedBox(height: 6),
                const GearixSkeleton.text(width: 100),
                const SizedBox(height: 10),
                Row(
                  children: [
                    GearixSkeleton(width: 88, height: 32, radius: 8),
                    const Spacer(),
                    const GearixSkeleton.text(width: 70, height: 18),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Error / Retry state
// ─────────────────────────────────────────────────────────────────────────────

class GearixErrorState extends StatelessWidget {
  const GearixErrorState({
    super.key,
    this.message,
    this.onRetry,
    this.icon = Icons.wifi_off_rounded,
  });

  final String? message;
  final VoidCallback? onRetry;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 52, color: gearix.textSecondary),
            const SizedBox(height: 16),
            Text(
              message ?? context.l10n.coreError,
              textAlign: TextAlign.center,
              style: TextStyle(color: gearix.textSecondary, fontSize: 15),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(context.l10n.coreRetry),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// GearixAnimatedButton — press scale + gradient button
// ─────────────────────────────────────────────────────────────────────────────

class GearixAnimatedButton extends StatefulWidget {
  const GearixAnimatedButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.width = double.infinity,
    this.height = 52,
    this.radius = 12.0,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final double width;
  final double height;
  final double radius;

  @override
  State<GearixAnimatedButton> createState() => _GearixAnimatedButtonState();
}

class _GearixAnimatedButtonState extends State<GearixAnimatedButton> {
  @override
  Widget build(BuildContext context) => SizedBox(
    width: widget.width,
    child: GradientButton(
      label: widget.label,
      onPressed: widget.onPressed,
      icon: widget.icon,
      height: widget.height,
      loading: widget.loading,
      radius: widget.radius,
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// GearixPageTransition — Hero + fade/slide wrapper for list→detail navigation
// ─────────────────────────────────────────────────────────────────────────────

class GearixFadeSlide extends StatelessWidget {
  const GearixFadeSlide({
    super.key,
    required this.child,
    required this.animation,
    this.slideOffset = const Offset(0, 0.04),
  });

  final Widget child;
  final Animation<double> animation;
  final Offset slideOffset;

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) return child;

    final curved = animation.drive(CurveTween(curve: GearixMotion.entrance));
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: slideOffset,
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Staggered entrance — animates children in with a delay cascade
// ─────────────────────────────────────────────────────────────────────────────

class GearixStaggered extends StatefulWidget {
  const GearixStaggered({
    super.key,
    required this.children,
    this.staggerMs = 60,
    this.itemDuration = GearixMotion.standard,
    this.slideOffset = const Offset(0, 0.06),
  });

  final List<Widget> children;
  final int staggerMs;
  final Duration itemDuration;
  final Offset slideOffset;

  @override
  State<GearixStaggered> createState() => _GearixStaggeredState();
}

class _GearixStaggeredState extends State<GearixStaggered> {
  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var index = 0; index < widget.children.length; index++)
        GearixReveal(
          delay: Duration(milliseconds: index * widget.staggerMs),
          duration: widget.itemDuration,
          offset: widget.slideOffset,
          fractionalOffset: true,
          child: widget.children[index],
        ),
    ],
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Animated counter — smooth number transitions
// ─────────────────────────────────────────────────────────────────────────────

class GearixAnimatedCount extends StatelessWidget {
  const GearixAnimatedCount({
    super.key,
    required this.count,
    this.style,
    this.duration = GearixMotion.quick,
  });

  final int count;
  final TextStyle? style;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: GearixMotion.adaptive(context, duration),
      transitionBuilder: (child, anim) => ScaleTransition(
        scale: anim,
        child: FadeTransition(opacity: anim, child: child),
      ),
      child: Text(
        localizedNumber(context, count),
        key: ValueKey(count),
        style: style,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Image loading placeholder with animated shimmer
// ─────────────────────────────────────────────────────────────────────────────

class GearixImagePlaceholder extends StatelessWidget {
  const GearixImagePlaceholder({
    super.key,
    required this.child,
    required this.isLoading,
    this.radius = 12.0,
  });

  final Widget child;
  final bool isLoading;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: GearixMotion.adaptive(context, GearixMotion.standard),
      child: isLoading
          ? GearixShimmer(
              key: const ValueKey('loading'),
              child: GearixSkeleton(
                width: double.infinity,
                height: double.infinity,
                radius: radius,
              ),
            )
          : child,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Empty state
// ─────────────────────────────────────────────────────────────────────────────

class GearixEmptyState extends StatelessWidget {
  const GearixEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: gearix.primary.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 38, color: gearix.primary),
            ),
            const SizedBox(height: 20),
            Text(
              title,
              style: TextStyle(
                color: gearix.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                fontFamily: 'GearixSans',
              ),
              textAlign: TextAlign.center,
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 8),
              Text(
                subtitle!,
                style: TextStyle(color: gearix.textSecondary, fontSize: 14),
                textAlign: TextAlign.center,
              ),
            ],
            if (action != null) ...[const SizedBox(height: 24), action!],
          ],
        ),
      ),
    );
  }
}
