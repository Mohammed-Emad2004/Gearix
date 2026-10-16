import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../navigation/app_routes.dart';
import '../theme/app_theme.dart';
import '../theme/design_tokens.dart';

/// Cinematic Gearix splash screen.
/// Runs once on cold startup, then navigates to [nextRoute].
/// Fully styled for both Dark Mode and Light Mode.
class SplashScreen extends StatefulWidget {
  const SplashScreen({
    super.key,
    this.nextRoute = AppRoutes.onboarding,
    this.themeMode,
  });

  final String nextRoute;
  final ThemeMode? themeMode;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _master;
  late final AnimationController _pulseCtrl;
  late final AnimationController _exitCtrl;

  late final Animation<double> _bgFade;
  late final Animation<double> _circuitLeft;
  late final Animation<double> _circuitRight;
  late final Animation<double> _logoScaleAnim;
  late final Animation<double> _logoFade;
  late final Animation<double> _wordmarkFade;
  late final Animation<double> _taglineFade;
  late final Animation<double> _exitFade;

  bool _started = false;

  bool _resolveIsDark(BuildContext context) {
    if (widget.themeMode == ThemeMode.dark) return true;
    if (widget.themeMode == ThemeMode.light) return false;
    return context.isDark;
  }

  @override
  void initState() {
    super.initState();
    final initialDark = widget.themeMode != ThemeMode.light;
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: initialDark
            ? Brightness.light
            : Brightness.dark,
        systemNavigationBarColor: initialDark
            ? const Color(0xFF070B14)
            : const Color(0xFFF8FAFD),
        systemNavigationBarIconBrightness: initialDark
            ? Brightness.light
            : Brightness.dark,
      ),
    );

    _master = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );

    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );

    _exitCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );

    _bgFade = CurvedAnimation(
      parent: _master,
      curve: const Interval(0.0, 0.25, curve: Curves.easeOut),
    );
    _circuitLeft = CurvedAnimation(
      parent: _master,
      curve: const Interval(0.08, 0.52, curve: Curves.easeOutCubic),
    );
    _circuitRight = CurvedAnimation(
      parent: _master,
      curve: const Interval(0.14, 0.58, curve: Curves.easeOutCubic),
    );
    _logoScaleAnim = Tween<double>(begin: 0.55, end: 1.0).animate(
      CurvedAnimation(
        parent: _master,
        curve: const Interval(0.38, 0.74, curve: Curves.easeOutBack),
      ),
    );
    _logoFade = CurvedAnimation(
      parent: _master,
      curve: const Interval(0.33, 0.64, curve: Curves.easeOut),
    );
    _wordmarkFade = CurvedAnimation(
      parent: _master,
      curve: const Interval(0.60, 0.82, curve: Curves.easeOut),
    );
    _taglineFade = CurvedAnimation(
      parent: _master,
      curve: const Interval(0.72, 0.92, curve: Curves.easeOut),
    );
    _exitFade = Tween<double>(
      begin: 1.0,
      end: 0.0,
    ).animate(CurvedAnimation(parent: _exitCtrl, curve: Curves.easeIn));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isDark = _resolveIsDark(context);
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        systemNavigationBarColor: isDark
            ? const Color(0xFF070B14)
            : const Color(0xFFF8FAFD),
        systemNavigationBarIconBrightness: isDark
            ? Brightness.light
            : Brightness.dark,
      ),
    );
    if (!_started) {
      _started = true;
      _runSequence();
    }
  }

  Timer? _timer;

  Future<void> _safeDelay(Duration duration) {
    final completer = Completer<void>();
    _timer = Timer(duration, () {
      if (!completer.isCompleted) completer.complete();
    });
    return completer.future;
  }

  Future<void> _runSequence() async {
    final reduceMotion = context.reduceMotion;
    if (reduceMotion) {
      await _safeDelay(const Duration(milliseconds: 380));
    } else {
      await _master.forward();
      if (!mounted) return;
      _pulseCtrl.repeat(reverse: true);
      await _safeDelay(const Duration(milliseconds: 280));
      if (!mounted) return;
      _pulseCtrl.stop();
      await _exitCtrl.forward();
    }
    if (mounted) {
      _navigate();
    }
  }

  void _navigate() {
    _timer?.cancel();
    if (mounted) {
      Navigator.of(context).pushReplacementNamed(widget.nextRoute);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _master.dispose();
    _pulseCtrl.dispose();
    _exitCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _resolveIsDark(context);
    final reduceMotion = context.reduceMotion;
    if (reduceMotion) {
      return _StaticSplash(nextRoute: widget.nextRoute, isDark: isDark);
    }

    final size = MediaQuery.sizeOf(context);

    return GestureDetector(
      onTap: _navigate,
      behavior: HitTestBehavior.opaque,
      child: AnimatedBuilder(
        animation: Listenable.merge([_master, _pulseCtrl, _exitCtrl]),
        builder: (ctx, _) {
          final pulseOpacity =
              (_logoFade.value * 0.45 * math.sin(_pulseCtrl.value * math.pi))
                  .clamp(0.0, 0.45);
          final pulseScale = 1.0 + _pulseCtrl.value * 0.12;

          return FadeTransition(
            opacity: _exitFade,
            child: _SplashContent(
              size: size,
              isDark: isDark,
              bgFade: _bgFade.value,
              circuitLeft: _circuitLeft.value,
              circuitRight: _circuitRight.value,
              logoScale: _logoScaleAnim.value,
              logoFade: _logoFade.value,
              wordmarkFade: _wordmarkFade.value,
              taglineFade: _taglineFade.value,
              pulseOpacity: pulseOpacity,
              pulseScale: pulseScale,
            ),
          );
        },
      ),
    );
  }
}

class _StaticSplash extends StatelessWidget {
  const _StaticSplash({required this.nextRoute, this.isDark = true});
  final String nextRoute;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: isDark ? const Color(0xFF070B14) : const Color(0xFFF8FAFD),
      alignment: Alignment.center,
      child: Image.asset(
        'assets/images/gearix_logo.png',
        width: 110,
        height: 110,
        semanticLabel: 'Gearix',
      ),
    );
  }
}

class _SplashContent extends StatelessWidget {
  const _SplashContent({
    required this.size,
    required this.isDark,
    required this.bgFade,
    required this.circuitLeft,
    required this.circuitRight,
    required this.logoScale,
    required this.logoFade,
    required this.wordmarkFade,
    required this.taglineFade,
    required this.pulseOpacity,
    required this.pulseScale,
  });

  final Size size;
  final bool isDark;
  final double bgFade;
  final double circuitLeft;
  final double circuitRight;
  final double logoScale;
  final double logoFade;
  final double wordmarkFade;
  final double taglineFade;
  final double pulseOpacity;
  final double pulseScale;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: isDark
          ? const Color(0xFF070B14)
          : const Color(0xFFF8FAFD),
      body: Stack(
        children: [
          // Radial glow background
          Positioned.fill(
            child: Opacity(
              opacity: bgFade.clamp(0.0, 1.0),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0.0, -0.12),
                    radius: 1.1,
                    colors: isDark
                        ? const [
                            Color(0xFF0D2A4F),
                            Color(0xFF0A1428),
                            Color(0xFF070B14),
                          ]
                        : const [
                            Color(0xFFE0F2FE),
                            Color(0xFFEDF5FF),
                            Color(0xFFF8FAFD),
                          ],
                  ),
                ),
              ),
            ),
          ),

          // Animated circuit lines
          Positioned.fill(
            child: CustomPaint(
              painter: _CircuitPainter(
                leftProgress: circuitLeft,
                rightProgress: circuitRight,
                width: size.width,
                height: size.height,
                isDark: isDark,
              ),
            ),
          ),

          // Pulse ring
          if (pulseOpacity > 0.01)
            Center(
              child: Opacity(
                opacity: pulseOpacity,
                child: Transform.scale(
                  scale: pulseScale,
                  child: Container(
                    width: 178,
                    height: 178,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isDark
                            ? const Color(0xFF00D8FF)
                            : const Color(0xFF0284C7).withValues(alpha: 0.65),
                        width: 1.4,
                      ),
                    ),
                  ),
                ),
              ),
            ),

          // Refined glow effect behind logo
          if (logoFade > 0.05)
            Center(
              child: Opacity(
                opacity: (logoFade * (isDark ? 0.7 : 0.85)).clamp(0.0, 0.85),
                child: Container(
                  width: 140,
                  height: 140,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: isDark
                        ? [
                            BoxShadow(
                              color: const Color(0xFF00D8FF)
                                  .withValues(alpha: 0.38),
                              blurRadius: 46,
                              spreadRadius: 6,
                            ),
                            BoxShadow(
                              color: const Color(0xFF15B8FF)
                                  .withValues(alpha: 0.22),
                              blurRadius: 90,
                              spreadRadius: 18,
                            ),
                          ]
                        : [
                            BoxShadow(
                              color: const Color(0xFF38BDF8)
                                  .withValues(alpha: 0.35),
                              blurRadius: 42,
                              spreadRadius: 4,
                            ),
                            BoxShadow(
                              color: const Color(0xFF0284C7)
                                  .withValues(alpha: 0.15),
                              blurRadius: 70,
                              spreadRadius: 10,
                            ),
                            BoxShadow(
                              color: const Color(0xFF0F172A)
                                  .withValues(alpha: 0.06),
                              blurRadius: 20,
                              offset: const Offset(0, 6),
                            ),
                          ],
                  ),
                ),
              ),
            ),

          // Subtle protective backing in Light Mode to ensure exceptional contrast
          if (!isDark && logoFade > 0.05)
            Center(
              child: Opacity(
                opacity: (logoFade * 0.9).clamp(0.0, 0.9),
                child: Container(
                  width: 122,
                  height: 122,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.75),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0284C7).withValues(alpha: 0.08),
                        blurRadius: 24,
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // Logo
          Center(
            child: Opacity(
              opacity: logoFade.clamp(0.0, 1.0),
              child: Transform.scale(
                scale: logoScale,
                child: Image.asset(
                  'assets/images/gearix_logo.png',
                  width: 118,
                  height: 118,
                  semanticLabel: 'Gearix logo',
                ),
              ),
            ),
          ),

          // Wordmark + tagline
          Align(
            alignment: const Alignment(0, 0.54),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Opacity(
                  opacity: wordmarkFade.clamp(0.0, 1.0),
                  child: Text(
                    'GEARIX',
                    style: TextStyle(
                      fontFamily: 'GearixSans',
                      color: isDark ? Colors.white : const Color(0xFF0A1428),
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 7,
                    ),
                  ),
                ),
                const SizedBox(height: 7),
                Opacity(
                  opacity: taglineFade.clamp(0.0, 1.0),
                  child: ShaderMask(
                    shaderCallback: (bounds) => LinearGradient(
                      colors: isDark
                          ? const [Color(0xFF15B8FF), Color(0xFF00D8FF)]
                          : const [Color(0xFF0F6DFF), Color(0xFF0284C7)],
                    ).createShader(bounds),
                    child: const Text(
                      'POWERING YOUR SETUP',
                      style: TextStyle(
                        fontFamily: 'GearixSans',
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 3.5,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CircuitPainter extends CustomPainter {
  const _CircuitPainter({
    required this.leftProgress,
    required this.rightProgress,
    required this.width,
    required this.height,
    this.isDark = true,
  });

  final double leftProgress;
  final double rightProgress;
  final double width;
  final double height;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    final paint = Paint()
      ..color = isDark ? const Color(0xFF15B8FF) : const Color(0xFF0284C7)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final dotPaint = Paint()
      ..color = isDark ? const Color(0xFF00D8FF) : const Color(0xFF0EA5E9)
      ..style = PaintingStyle.fill;

    // Left arm: horizontal line from left edge to near-center
    _drawArm(
      canvas,
      paint: paint,
      dotPaint: dotPaint,
      start: Offset(0, cy),
      elbow: Offset(cx - 82, cy),
      end: Offset(cx - 66, cy),
      progress: leftProgress,
    );

    // Right arm: horizontal line from right edge to near-center
    _drawArm(
      canvas,
      paint: paint,
      dotPaint: dotPaint,
      start: Offset(size.width, cy),
      elbow: Offset(cx + 82, cy),
      end: Offset(cx + 66, cy),
      progress: rightProgress,
    );

    // Top subtle vertical accent
    if (leftProgress > 0.55) {
      final t = ((leftProgress - 0.55) / 0.45).clamp(0.0, 1.0);
      final accentPaint = Paint()
        ..color = (isDark ? const Color(0xFF15B8FF) : const Color(0xFF0284C7))
            .withValues(alpha: isDark ? 0.3 : 0.4)
        ..strokeWidth = 0.9
        ..style = PaintingStyle.stroke;
      canvas.drawLine(
        Offset(cx, cy - 70),
        Offset(cx, cy - 70 - 36 * t),
        accentPaint,
      );
    }
  }

  void _drawArm(
    Canvas canvas, {
    required Paint paint,
    required Paint dotPaint,
    required Offset start,
    required Offset elbow,
    required Offset end,
    required double progress,
  }) {
    if (progress <= 0) return;
    final seg1 = (elbow - start).distance;
    final seg2 = (end - elbow).distance;
    final total = seg1 + seg2;
    final drawn = total * progress;

    if (drawn <= seg1) {
      final t = drawn / seg1;
      canvas.drawLine(start, Offset.lerp(start, elbow, t)!, paint);
    } else {
      canvas.drawLine(start, elbow, paint);
      final drawn2 = (drawn - seg1).clamp(0.0, seg2);
      final t2 = drawn2 / seg2;
      canvas.drawLine(elbow, Offset.lerp(elbow, end, t2)!, paint);
      canvas.drawCircle(elbow, 3, dotPaint);
    }
  }

  @override
  bool shouldRepaint(_CircuitPainter old) =>
      old.leftProgress != leftProgress ||
      old.rightProgress != rightProgress ||
      old.isDark != isDark;
}
