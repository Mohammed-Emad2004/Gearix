import 'package:material_ui/material_ui.dart';

import '../theme/design_tokens.dart';

/// A finite entrance which does not replay when cart, locale, or theme rebuilds.
/// Staggers are bounded and share one controller; no delayed callbacks survive
/// navigation. Child layout and input remain available throughout the reveal.
class GearixReveal extends StatefulWidget {
  const GearixReveal({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.offset = const Offset(0, 12),
    this.duration = GearixMotion.reveal,
    this.fractionalOffset = false,
  });

  final Widget child;
  final Duration delay;
  final Offset offset;
  final Duration duration;
  final bool fractionalOffset;

  @override
  State<GearixReveal> createState() => _GearixRevealState();
}

class _GearixRevealState extends State<GearixReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _progress;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    assert(!widget.delay.isNegative && !widget.duration.isNegative);
    final delay = widget.delay > GearixMotion.maxStagger
        ? GearixMotion.maxStagger
        : widget.delay;
    final total = widget.duration + delay;
    _controller = AnimationController(vsync: this, duration: total);
    _progress = _controller.drive(
      CurveTween(
        curve: Interval(
          total == Duration.zero
              ? 0
              : delay.inMicroseconds / total.inMicroseconds,
          1,
          curve: GearixMotion.entrance,
        ),
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _controller.value = 1;
      _started = true;
    } else if (!_started) {
      _started = true;
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _progress,
    child: widget.child,
    builder: (context, child) {
      final progress = context.reduceMotion ? 1.0 : _progress.value;
      final offset = widget.offset * (1 - progress);
      return Opacity(
        opacity: progress,
        child: widget.fractionalOffset
            ? FractionalTranslation(translation: offset, child: child)
            : Transform.translate(offset: offset, child: child),
      );
    },
  );
}

/// Main destinations crossfade in place; deeper routes enter from the reading
/// direction. The outgoing route follows the same path naturally on back.
class GearixPageTransition extends StatelessWidget {
  const GearixPageTransition({
    super.key,
    required this.animation,
    required this.child,
    this.slide = true,
  });
  final Animation<double> animation;
  final Widget child;
  final bool slide;

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) return child;
    final progress = animation.drive(CurveTween(curve: GearixMotion.entrance));
    final content = slide
        ? SlideTransition(
            position: Tween<Offset>(
              begin: Offset(
                Directionality.of(context) == TextDirection.rtl ? -.025 : .025,
                .012,
              ),
              end: Offset.zero,
            ).animate(progress),
            child: child,
          )
        : child;
    return FadeTransition(opacity: progress, child: content);
  }
}
