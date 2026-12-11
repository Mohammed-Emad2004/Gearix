import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models/product.dart';
import '../theme/app_theme.dart';
import '../theme/design_tokens.dart';
import 'catalog/product_artwork.dart';

/// Presentation only. Call after the existing store accepts an addition.
class CartMotionScope extends StatefulWidget {
  const CartMotionScope({super.key, required this.child});
  final Widget child;
  static const flightDuration = Duration(milliseconds: 640);

  static CartMotionScopeState? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_CartMotionHost>()?.state;

  @override
  State<CartMotionScope> createState() => CartMotionScopeState();
}

class CartMotionScopeState extends State<CartMotionScope> {
  final _targets = <_CartMotionTargetState>{};
  final _flights = <OverlayEntry>{};

  /// Capture geometry before a store rebuild can remove the source, as happens
  /// when adding an empty-cart recommendation. Never delays a cart operation.
  void flyToCart({
    required BuildContext sourceContext,
    required GlobalKey sourceKey,
    required Product product,
    GlobalKey? fallbackKey,
    int angleIndex = 0,
  }) {
    if (!mounted || !sourceContext.mounted || sourceContext.reduceMotion) {
      return;
    }
    final route = ModalRoute.of(sourceContext);
    if (route != null && !route.isCurrent) return;
    final overlay = Overlay.maybeOf(sourceContext, rootOverlay: true);
    final overlayBox = overlay?.context.findRenderObject();
    if (overlay == null || overlayBox is! RenderBox || !overlayBox.hasSize) {
      return;
    }
    final candidates =
        _targets
            .where(
              (target) =>
                  target.mounted &&
                  ModalRoute.of(target.context) == route &&
                  TickerMode.valuesOf(target.context).enabled &&
                  _visibleBounds(target._iconKey.currentContext, overlayBox) !=
                      null,
            )
            .toList()
          ..sort((a, b) => b.widget.priority.compareTo(a.widget.priority));
    if (candidates.isEmpty) return;
    final target = candidates.first;
    final source =
        _visibleBounds(sourceKey.currentContext, overlayBox) ??
        _visibleBounds(fallbackKey?.currentContext, overlayBox);
    if (source == null) {
      target._impact();
      return;
    }
    // Bound visual work without dropping or coalescing cart operations.
    if (_flights.length >= 6) _removeFlight(_flights.first);
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (context) => _CartFlight(
        source: source,
        overlayBox: overlayBox,
        initialSize: overlayBox.size,
        sourceRoute: route,
        target: target,
        product: product,
        angleIndex: angleIndex,
        onFinished: (arrived) {
          _removeFlight(entry);
          if (arrived && mounted && target.mounted) target._impact();
        },
      ),
    );
    _flights.add(entry);
    overlay.insert(entry);
  }

  void _removeFlight(OverlayEntry entry) {
    if (!_flights.remove(entry)) return;
    entry.remove();
    entry.dispose();
  }

  @override
  void dispose() {
    for (final entry in _flights.toList()) {
      _removeFlight(entry);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _CartMotionHost(state: this, child: widget.child);
}

class _CartMotionHost extends InheritedWidget {
  const _CartMotionHost({required this.state, required super.child});
  final CartMotionScopeState state;
  @override
  bool updateShouldNotify(_CartMotionHost oldWidget) =>
      state != oldWidget.state;
}

// Respect scroll viewports and clipping, including an offscreen details gallery.
Rect? _visibleBounds(BuildContext? context, RenderBox overlay) {
  if (context == null || !context.mounted) return null;
  final object = context.findRenderObject();
  if (object is! RenderBox ||
      !object.attached ||
      !object.hasSize ||
      object.size.isEmpty) {
    return null;
  }
  final bounds = MatrixUtils.transformRect(
    object.getTransformTo(overlay),
    Offset.zero & object.size,
  );
  if (!bounds.isFinite || bounds.isEmpty) return null;
  var visible = bounds.intersect(Offset.zero & overlay.size);
  RenderObject child = object;
  for (
    RenderObject? parent = child.parent;
    parent != null && parent != overlay;
    parent = child.parent
  ) {
    final clip = parent.describeApproximatePaintClip(child);
    if (clip != null) {
      visible = visible.intersect(
        MatrixUtils.transformRect(parent.getTransformTo(overlay), clip),
      );
    }
    child = parent;
  }
  return visible.isEmpty || !visible.contains(bounds.center) ? null : bounds;
}

class _CartFlight extends StatefulWidget {
  const _CartFlight({
    required this.source,
    required this.overlayBox,
    required this.initialSize,
    required this.sourceRoute,
    required this.target,
    required this.product,
    required this.angleIndex,
    required this.onFinished,
  });
  final Rect source;
  final RenderBox overlayBox;
  final Size initialSize;
  final ModalRoute<dynamic>? sourceRoute;
  final _CartMotionTargetState target;
  final Product product;
  final int angleIndex;
  final ValueChanged<bool> onFinished;
  @override
  State<_CartFlight> createState() => _CartFlightState();
}

class _CartFlightState extends State<_CartFlight>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: CartMotionScope.flightDuration,
  )..addListener(_tick);
  bool _finished = false;
  Rect? _destination;

  @override
  void initState() {
    super.initState();
    _destination = _visibleBounds(
      widget.target._iconKey.currentContext,
      widget.overlayBox,
    );
    _controller.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _controller.stop();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _finish(false);
      });
    }
  }

  void _tick() {
    if (_finished) return;
    if (!(widget.sourceRoute?.isCurrent ?? true) ||
        !widget.target.mounted ||
        !widget.overlayBox.attached ||
        widget.overlayBox.size != widget.initialSize) {
      _finish(false);
      return;
    }
    _destination = _visibleBounds(
      widget.target._iconKey.currentContext,
      widget.overlayBox,
    );
    if (_destination == null) {
      _finish(false);
    } else if (_controller.isCompleted) {
      _finish(true);
    }
  }

  void _finish(bool arrived) {
    if (_finished) return;
    _finished = true;
    _controller.stop();
    widget.onFinished(arrived);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final extent = widget.source.shortestSide.clamp(48.0, 112.0);
    return Positioned.fill(
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              AnimatedBuilder(
                animation: _controller,
                child: RepaintBoundary(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      color: context.gearix.surface.withValues(alpha: .88),
                      border: Border.all(
                        color: context.gearix.accent.withValues(alpha: .3),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: context.gearix.glow.withValues(alpha: .18),
                          blurRadius: 18,
                        ),
                      ],
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(5),
                      child: ProductArtwork(
                        product: widget.product,
                        angleIndex: widget.angleIndex,
                      ),
                    ),
                  ),
                ),
                builder: (context, child) {
                  final t = Curves.easeInOutCubic.transform(_controller.value);
                  final start = widget.source.center;
                  final end = _destination?.center ?? start;
                  final lift = (56 + (end.dx - start.dx).abs() * .12).clamp(
                    56.0,
                    140.0,
                  );
                  final control = Offset(
                    (start.dx + end.dx) / 2,
                    math.max(20, math.min(start.dy, end.dy) - lift),
                  );
                  final point =
                      start * ((1 - t) * (1 - t)) +
                      control * (2 * (1 - t) * t) +
                      end * (t * t);
                  final opacity =
                      1 -
                      Curves.easeIn.transform(
                        ((_controller.value - .8) / .2).clamp(0.0, 1.0),
                      );
                  return Positioned(
                    left: point.dx - extent / 2,
                    top: point.dy - extent / 2,
                    width: extent,
                    height: extent,
                    child: Transform.scale(
                      scale: 1 - .84 * t,
                      child: Opacity(
                        opacity: opacity,
                        child: SizedBox(
                          key: const ValueKey('cart-flight'),
                          child: child,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Keeps the current icon design; the badge always reads the actual store count.
class CartMotionTarget extends StatefulWidget {
  const CartMotionTarget({
    super.key,
    required this.count,
    required this.child,
    this.backgroundColor,
    this.textColor,
    this.compact = false,
    this.priority = 0,
  });
  final int count;
  final Widget child;
  final Color? backgroundColor;
  final Color? textColor;
  final bool compact;
  final int priority;
  @override
  State<CartMotionTarget> createState() => _CartMotionTargetState();
}

class _CartMotionTargetState extends State<CartMotionTarget>
    with SingleTickerProviderStateMixin {
  final _iconKey = GlobalKey();
  CartMotionScopeState? _scope;
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = CartMotionScope.maybeOf(context);
    if (scope != _scope) {
      _scope?._targets.remove(this);
      _scope = scope;
      _scope?._targets.add(this);
    }
    if (context.reduceMotion) _controller.reset();
  }

  void _impact() {
    if (mounted && !context.reduceMotion) _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _scope?._targets.remove(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.compact && widget.count > 99
        ? '${localizedNumber(context, 99)}+'
        : localizedNumber(context, widget.count);
    return AnimatedBuilder(
      animation: _controller,
      child: Badge(
        isLabelVisible: widget.count > 0,
        backgroundColor: widget.backgroundColor ?? context.gearix.accent,
        textColor: widget.textColor,
        label: Semantics(
          label: localizedNumber(context, widget.count),
          liveRegion: true,
          child: ExcludeSemantics(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: .86, end: 1),
              duration: GearixMotion.adaptive(
                context,
                const Duration(milliseconds: 280),
              ),
              curve: Curves.easeOutBack,
              builder: (context, scale, child) =>
                  Transform.scale(scale: scale, child: child),
              child: ClipRect(
                child: AnimatedSwitcher(
                  duration: GearixMotion.adaptive(
                    context,
                    const Duration(milliseconds: 220),
                  ),
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(
                      scale: Tween<double>(begin: .86, end: 1).animate(
                        CurvedAnimation(
                          parent: animation,
                          curve: Curves.easeOutBack,
                        ),
                      ),
                      child: SlideTransition(
                        position: Tween(
                          begin: const Offset(0, .55),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                  ),
                  child: Text(
                    label,
                    key: ValueKey(widget.count),
                    style: widget.compact
                        ? const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          )
                        : null,
                  ),
                ),
              ),
            ),
          ),
        ),
        child: RepaintBoundary(key: _iconKey, child: widget.child),
      ),
      builder: (context, child) {
        final t = _controller.value;
        final pulse = math.sin(t * math.pi) * (1 - t);
        return Transform.translate(
          offset: Offset(math.sin(t * math.pi * 6) * 3 * math.pow(1 - t, 2), 0),
          child: Transform.scale(
            key: const ValueKey('cart-impact'),
            scale: 1 + .23 * pulse,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: context.gearix.accent.withValues(alpha: .25 * pulse),
                    blurRadius: 12 * pulse,
                    spreadRadius: 3 * pulse,
                  ),
                ],
              ),
              child: child,
            ),
          ),
        );
      },
    );
  }
}
