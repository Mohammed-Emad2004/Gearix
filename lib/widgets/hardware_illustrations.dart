import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';

/// The official Gearix brand emblem with high-tech glow and squircle styling.
class GearixBrandBadge extends StatelessWidget {
  const GearixBrandBadge({
    super.key,
    this.diameter = 166,
    this.showGlow = true,
  });

  final double diameter;
  final bool showGlow;

  @override
  Widget build(BuildContext context) {
    final radius = diameter * 0.22;
    return Semantics(
      label: context.l10n.coreBrandLogo,
      image: true,
      child: Container(
        width: diameter,
        height: diameter,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: showGlow
              ? [
                  BoxShadow(
                    color: const Color(0xFF00D8FF).withValues(alpha: 0.35),
                    blurRadius: diameter * 0.18,
                    spreadRadius: diameter * 0.02,
                  ),
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.45),
                    blurRadius: diameter * 0.12,
                    offset: Offset(0, diameter * 0.06),
                  ),
                ]
              : null,
        ),
        clipBehavior: Clip.antiAlias,
        child: Image.asset(
          'assets/images/gearix_logo.png',
          width: diameter,
          height: diameter,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => SizedBox.square(
            dimension: diameter,
            child: const CustomPaint(painter: _BrandBadgePainter()),
          ),
        ),
      ),
    );
  }
}

/// A scalable laptop illustration that does not need an image asset.
class LaptopIllustration extends StatelessWidget {
  const LaptopIllustration({super.key, this.width = 100, this.height = 100});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: context.l10n.coreLaptop,
      image: true,
      child: SizedBox(
        width: width,
        height: height,
        child: const CustomPaint(painter: _LaptopPainter()),
      ),
    );
  }
}

/// A scalable desktop tower illustration that does not need an image asset.
class DesktopTowerIllustration extends StatelessWidget {
  const DesktopTowerIllustration({
    super.key,
    this.width = 86,
    this.height = 100,
  });

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: context.l10n.coreDesktop,
      image: true,
      child: SizedBox(
        width: width,
        height: height,
        child: const CustomPaint(painter: _TowerPainter()),
      ),
    );
  }
}

Path _polygon(List<Offset> points) {
  return Path()..addPolygon(points, true);
}

void _fillPolygon(Canvas canvas, List<Offset> points, Paint paint) {
  canvas.drawPath(_polygon(points), paint);
}

class _BrandBadgePainter extends CustomPainter {
  const _BrandBadgePainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 166, size.height / 166);
    const bounds = Rect.fromLTWH(0, 0, 166, 166);
    canvas.clipPath(Path()..addOval(bounds));
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(.4, -.95),
          radius: 1.5,
          colors: [Color(0xff5e5e61), Color(0xff17191c), Color(0xff03080c)],
          stops: [0, .46, 1],
        ).createShader(bounds),
    );

    // Metallic blue ribbons continue behind the emblem.
    final ribbon = Path()
      ..moveTo(18, 167)
      ..cubicTo(27, 131, 31, 116, 59, 91)
      ..lineTo(142, 17)
      ..lineTo(155, 32)
      ..lineTo(69, 107)
      ..cubicTo(37, 133, 38, 143, 35, 166)
      ..close();
    canvas.drawPath(
      ribbon,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xff01d6f0), Color(0xff006f96), Color(0xff071c35)],
        ).createShader(bounds),
    );
    final ribbonEdge = Path()
      ..moveTo(9, 141)
      ..lineTo(55, 95)
      ..lineTo(139, 18);
    canvas.drawPath(
      ribbonEdge,
      Paint()
        ..color = const Color(0xffb0edf1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .65,
    );
    canvas.drawPath(
      Path()
        ..moveTo(28, 141)
        ..cubicTo(25, 117, 31, 99, 56, 81)
        ..lineTo(157, -9)
        ..lineTo(164, -3)
        ..lineTo(62, 94)
        ..cubicTo(39, 112, 32, 124, 28, 141)
        ..close(),
      Paint()..color = const Color(0xff09131c),
    );
    canvas.drawPath(
      Path()
        ..moveTo(29, 128)
        ..cubicTo(26, 110, 34, 98, 49, 88)
        ..cubicTo(29, 111, 35, 125, 39, 133)
        ..cubicTo(34, 132, 31, 131, 29, 128)
        ..close(),
      Paint()..color = const Color(0xff00bbd6),
    );

    // An angular silver dragon silhouette, intentionally kept as vector art.
    final crest = Path()
      ..moveTo(22, 94)
      ..lineTo(29, 83)
      ..lineTo(37, 79)
      ..lineTo(48, 65)
      ..lineTo(47, 72)
      ..lineTo(66, 49)
      ..lineTo(61, 62)
      ..lineTo(92, 36)
      ..lineTo(78, 55)
      ..lineTo(116, 29)
      ..lineTo(102, 46)
      ..lineTo(77, 62)
      ..lineTo(106, 51)
      ..lineTo(94, 62)
      ..lineTo(71, 71)
      ..lineTo(92, 66)
      ..lineTo(80, 77)
      ..lineTo(62, 82)
      ..lineTo(48, 93)
      ..lineTo(39, 96)
      ..lineTo(36, 102)
      ..lineTo(24, 101)
      ..lineTo(18, 97)
      ..close();
    canvas.drawPath(
      crest.shift(const Offset(1.5, 2.5)),
      Paint()..color = const Color(0xff020507),
    );
    canvas.drawPath(
      crest,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white, Color(0xff6d7375), Color(0xffe4e9e7)],
          stops: [0, .65, 1],
        ).createShader(const Rect.fromLTWH(15, 30, 105, 74)),
    );
    final crestDetails = Paint()
      ..color = const Color(0xff323b40)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeJoin = StrokeJoin.round;
    for (final points in [
      [const Offset(30, 88), const Offset(55, 78), const Offset(83, 59)],
      [const Offset(37, 85), const Offset(54, 69), const Offset(76, 53)],
      [const Offset(24, 97), const Offset(35, 93), const Offset(47, 88)],
    ]) {
      canvas.drawPath(Path()..addPolygon(points, false), crestDetails);
    }
    _fillPolygon(canvas, const [
      Offset(35, 85),
      Offset(46, 81),
      Offset(42, 87),
      Offset(36, 88),
    ], Paint()..color = const Color(0xff9be64a));
    _fillPolygon(canvas, const [
      Offset(22, 94),
      Offset(29, 94),
      Offset(24, 98),
    ], Paint()..color = const Color(0xff151a1e));

    final wordPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Colors.white, Color(0xff959ba0), Color(0xff282f37)],
        stops: [0, .48, .52],
      ).createShader(const Rect.fromLTWH(53, 73, 100, 29));
    final word = TextPainter(
      text: TextSpan(
        text: 'GEARIX',
        style: TextStyle(
          fontFamily: 'GearixSans',
          fontSize: 25,
          fontWeight: FontWeight.w900,
          letterSpacing: -1.0,
          foreground: wordPaint,
          shadows: const [Shadow(blurRadius: 2, offset: Offset(1, 2))],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    word.paint(canvas, const Offset(54, 72));
    word.dispose();
    final caption = TextPainter(
      text: const TextSpan(
        text: 'A  P  P',
        style: TextStyle(
          fontFamily: 'GearixSans',
          color: Color(0xff2697b6),
          fontSize: 4.5,
          letterSpacing: 4,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    caption.paint(canvas, const Offset(94, 104));
    caption.dispose();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BrandBadgePainter oldDelegate) => false;
}

class _LaptopPainter extends CustomPainter {
  const _LaptopPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    _fillPolygon(canvas, const [
      Offset(7, 20),
      Offset(65, 1),
      Offset(67, 57),
      Offset(18, 76),
    ], Paint()..color = const Color(0xff242528));
    _fillPolygon(canvas, const [
      Offset(11, 23),
      Offset(62, 7),
      Offset(62, 53),
      Offset(21, 68),
    ], Paint()..color = const Color(0xffd2d5d6));
    final screen = _polygon(const [
      Offset(14, 27),
      Offset(60, 12),
      Offset(60, 50),
      Offset(23, 63),
    ]);
    canvas.drawPath(
      screen,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xfff2f9ff), Color(0xff4ac7ff), Color(0xff0064e8)],
          stops: [0, .53, 1],
        ).createShader(const Rect.fromLTWH(14, 19, 46, 43)),
    );
    canvas.save();
    canvas.clipPath(screen);
    canvas.drawPath(
      Path()
        ..moveTo(12, 40)
        ..cubicTo(32, 24, 44, 35, 64, 25)
        ..lineTo(65, 8)
        ..lineTo(12, 22)
        ..close(),
      Paint()..color = const Color(0xffeaf7ff),
    );
    canvas.restore();
    _fillPolygon(canvas, const [
      Offset(18, 74),
      Offset(66, 56),
      Offset(99, 78),
      Offset(66, 99),
    ], Paint()..color = const Color(0xff08090a));
    _fillPolygon(canvas, const [
      Offset(21, 74),
      Offset(66, 59),
      Offset(92, 77),
      Offset(64, 94),
    ], Paint()..color = const Color(0xff292a2b));

    // Keys are laid out on a perspective grid on the laptop deck.
    const a = Offset(26, 73);
    const b = Offset(64, 61);
    const c = Offset(81, 72);
    const d = Offset(44, 86);
    Offset point(double x, double y) {
      return Offset.lerp(Offset.lerp(a, b, x)!, Offset.lerp(d, c, x)!, y)!;
    }

    final keyPaint = Paint()..color = const Color(0xff898b8c);
    for (var row = 0; row < 5; row++) {
      for (var col = 0; col < 10; col++) {
        final left = col / 10;
        final top = row / 5;
        _fillPolygon(canvas, [
          point(left + .012, top + .025),
          point(left + .082, top + .025),
          point(left + .082, top + .155),
          point(left + .012, top + .155),
        ], keyPaint);
      }
    }
    _fillPolygon(canvas, const [
      Offset(58, 85),
      Offset(74, 77),
      Offset(82, 82),
      Offset(67, 91),
    ], Paint()..color = const Color(0xff919294));
    canvas.drawLine(
      const Offset(21, 74),
      const Offset(64, 94),
      Paint()
        ..color = const Color(0xff737577)
        ..strokeWidth = .65,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LaptopPainter oldDelegate) => false;
}

class _TowerPainter extends CustomPainter {
  const _TowerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 86, size.height / 100);
    _fillPolygon(canvas, const [
      Offset(1, 7),
      Offset(49, 1),
      Offset(85, 5),
      Offset(84, 94),
      Offset(48, 99),
      Offset(1, 94),
    ], Paint()..color = const Color(0xff171719));
    _fillPolygon(
      canvas,
      const [Offset(3, 10), Offset(48, 5), Offset(48, 94), Offset(3, 91)],
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xff363638), Color(0xff171719)],
        ).createShader(const Rect.fromLTWH(3, 5, 45, 90)),
    );
    _fillPolygon(
      canvas,
      const [Offset(50, 4), Offset(82, 7), Offset(81, 92), Offset(50, 95)],
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xff1e1e20), Color(0xff303033), Color(0xff202022)],
          stops: [0, .72, 1],
        ).createShader(const Rect.fromLTWH(50, 4, 32, 91)),
    );
    _fillPolygon(canvas, const [
      Offset(4, 8),
      Offset(49, 2),
      Offset(81, 6),
      Offset(49, 7),
    ], Paint()..color = const Color(0xff454548));
    _fillPolygon(canvas, const [
      Offset(8, 15),
      Offset(28, 12),
      Offset(27, 47),
      Offset(8, 49),
    ], Paint()..color = const Color(0xff141416));
    _fillPolygon(canvas, const [
      Offset(10, 16),
      Offset(23, 15),
      Offset(22, 28),
      Offset(18, 28),
      Offset(16, 40),
      Offset(11, 40),
    ], Paint()..color = const Color(0xff4b4b4d));
    _fillPolygon(canvas, const [
      Offset(26, 15),
      Offset(32, 13),
      Offset(32, 38),
      Offset(26, 40),
    ], Paint()..color = const Color(0xff323235));
    canvas.drawLine(
      const Offset(48, 7),
      const Offset(48, 96),
      Paint()
        ..color = const Color(0xff5b5b5d)
        ..strokeWidth = 1,
    );
    canvas.drawLine(
      const Offset(74, 8),
      const Offset(74, 93),
      Paint()
        ..color = const Color(0xff101012)
        ..strokeWidth = .8,
    );
    final ventPaint = Paint()
      ..color = const Color(0xff101012)
      ..strokeWidth = .8;
    for (var row = 0; row < 7; row++) {
      canvas.drawLine(
        Offset(11, 62 + row * 2.4),
        Offset(32, 61 + row * 2.4),
        ventPaint,
      );
    }
    canvas.drawOval(
      const Rect.fromLTWH(67.4, 20.2, 4.4, 7.3),
      Paint()..color = const Color(0xff090a0d),
    );
    canvas.drawOval(
      const Rect.fromLTWH(68.7, 21.7, 1.8, 4.1),
      Paint()..color = const Color(0xff2d5fe2),
    );
    _fillPolygon(canvas, const [
      Offset(7, 94),
      Offset(15, 95),
      Offset(15, 98),
      Offset(7, 97),
    ], Paint()..color = const Color(0xff08090a));
    _fillPolygon(canvas, const [
      Offset(66, 97),
      Offset(76, 95),
      Offset(76, 99),
      Offset(66, 100),
    ], Paint()..color = const Color(0xff08090a));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TowerPainter oldDelegate) => false;
}
