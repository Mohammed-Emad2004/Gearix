import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';

import '../../models/product.dart';

class ProductArtwork extends StatelessWidget {
  const ProductArtwork({
    required this.product,
    super.key,
    this.fit = BoxFit.contain,
    this.angleIndex = 0,
  });

  final Product product;
  final BoxFit fit;
  final int angleIndex;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: context.l10n.catArtworkSemantics(product.name),
      child: FittedBox(
        fit: fit,
        child: SizedBox(
          width: 210,
          height: 145,
          child: CustomPaint(
            painter: _ProductArtworkPainter(
              visual: product.visual,
              variant: product.visualVariant,
              angleIndex: angleIndex,
            ),
          ),
        ),
      ),
    );
  }
}

class _ProductArtworkPainter extends CustomPainter {
  const _ProductArtworkPainter({
    required this.visual,
    required this.variant,
    this.angleIndex = 0,
  });

  final ProductVisual visual;
  final int variant;
  final int angleIndex;

  static const _accentColors = [
    Color(0xFF139AD1),
    Color(0xFF7149EF),
    Color(0xFFE73CBD),
    Color(0xFFE4A424),
    Color(0xFF32A6A0),
    Color(0xFFDF3C4F),
  ];

  Color get accent => _accentColors[variant % _accentColors.length];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 210, size.height / 145);

    if (angleIndex == 2 && visual != ProductVisual.genericHardware) {
      _paintPortsAndCooling(canvas);
      canvas.restore();
      return;
    }

    if (angleIndex == 1) {
      // Isometric view perspective
      canvas.translate(8, 2);
      canvas.skew(-0.06, 0.03);
    }

    switch (visual) {
      case ProductVisual.gamingLaptop:
        _paintLaptop(canvas, true);
      case ProductVisual.slimLaptop:
        _paintLaptop(canvas, false);
      case ProductVisual.desktopTower:
        _paintTower(canvas);
      case ProductVisual.graphicsCard:
        _paintGraphicsCard(canvas);
      case ProductVisual.processor:
        _paintProcessor(canvas);
      case ProductVisual.memory:
        _paintMemory(canvas);
      case ProductVisual.storage:
        _paintStorage(canvas);
      case ProductVisual.motherboard:
        _paintMotherboard(canvas);
      case ProductVisual.powerSupply:
        _paintPowerSupply(canvas);
      case ProductVisual.cooling:
        _paintCooling(canvas);
      case ProductVisual.genericHardware:
        _paintGenericHardware(canvas);
      case ProductVisual.keyboard:
        _paintKeyboard(canvas);
      case ProductVisual.mouse:
        _paintMouse(canvas);
      case ProductVisual.headset:
        _paintHeadset(canvas);
    }
    canvas.restore();
  }

  void _paintGenericHardware(Canvas canvas) {
    final board = RRect.fromRectAndRadius(
      const Rect.fromLTWH(43, 20, 124, 105),
      const Radius.circular(12),
    );
    canvas.drawRRect(board, Paint()..color = const Color(0xFF1B2635));
    canvas.drawRRect(
      board,
      Paint()
        ..color = accent.withValues(alpha: .78)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    final module = RRect.fromRectAndRadius(
      const Rect.fromLTWH(77, 48, 56, 48),
      const Radius.circular(7),
    );
    canvas.drawRRect(module, Paint()..color = const Color(0xFF263447));
    canvas.drawRRect(
      module,
      Paint()
        ..color = const Color(0xFF9AAFC5).withValues(alpha: .8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    final tracePaint = Paint()
      ..color = accent.withValues(alpha: .8)
      ..strokeWidth = 2;
    for (final x in [59.0, 69.0, 141.0, 151.0]) {
      canvas.drawLine(Offset(x, 35), Offset(x, 47), tracePaint);
      canvas.drawLine(Offset(x, 97), Offset(x, 110), tracePaint);
    }
    for (final y in [39.0, 50.0, 94.0, 105.0]) {
      canvas.drawLine(Offset(57, y), Offset(75, y), tracePaint);
      canvas.drawLine(Offset(135, y), Offset(153, y), tracePaint);
    }
    for (final offset in const [
      Offset(53, 30),
      Offset(157, 30),
      Offset(53, 115),
      Offset(157, 115),
    ]) {
      canvas.drawCircle(offset, 2.6, Paint()..color = const Color(0xFFD6E0EA));
    }
  }

  void _paintMemory(Canvas canvas) {
    final body = RRect.fromRectAndRadius(
      const Rect.fromLTWH(28, 48, 154, 48),
      const Radius.circular(8),
    );
    canvas.drawRRect(body, Paint()..color = const Color(0xFF172333));
    canvas.drawRRect(
      body,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    for (var i = 0; i < 8; i++) {
      final x = 40.0 + i * 17;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, 57, 12, 28),
          const Radius.circular(3),
        ),
        Paint()..color = const Color(0xFF27394D),
      );
    }
    for (var i = 0; i < 14; i++) {
      canvas.drawRect(
        Rect.fromLTWH(43 + i * 9.2, 96, 5, 9),
        Paint()..color = const Color(0xFFD8B45A),
      );
    }
  }

  void _paintStorage(Canvas canvas) {
    final drive = RRect.fromRectAndRadius(
      const Rect.fromLTWH(48, 28, 114, 88),
      const Radius.circular(12),
    );
    canvas.drawRRect(drive, Paint()..color = const Color(0xFF172333));
    canvas.drawRRect(
      drive,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(61, 42, 88, 55),
        const Radius.circular(7),
      ),
      Paint()..color = const Color(0xFF25364A),
    );
    canvas.drawCircle(
      const Offset(142, 104),
      3,
      Paint()..color = const Color(0xFFD8B45A),
    );
    canvas.drawCircle(
      const Offset(57, 104),
      3,
      Paint()..color = const Color(0xFFD8B45A),
    );
  }

  void _paintMotherboard(Canvas canvas) {
    _paintGenericHardware(canvas);
    final socket = RRect.fromRectAndRadius(
      const Rect.fromLTWH(82, 52, 45, 38),
      const Radius.circular(4),
    );
    canvas.drawRRect(socket, Paint()..color = const Color(0xFF121B26));
    canvas.drawRRect(
      socket,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    for (var i = 0; i < 4; i++) {
      canvas.drawLine(
        Offset(137 + i * 4, 35),
        Offset(137 + i * 4, 106),
        Paint()
          ..color = const Color(0xFF9AAFC5)
          ..strokeWidth = 2,
      );
    }
  }

  void _paintPowerSupply(Canvas canvas) {
    final unit = RRect.fromRectAndRadius(
      const Rect.fromLTWH(37, 29, 136, 88),
      const Radius.circular(12),
    );
    canvas.drawRRect(unit, Paint()..color = const Color(0xFF17202B));
    canvas.drawRRect(
      unit,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.drawCircle(
      const Offset(89, 72),
      30,
      Paint()..color = const Color(0xFF0E141C),
    );
    canvas.drawCircle(
      const Offset(89, 72),
      27,
      Paint()
        ..color = accent.withValues(alpha: .7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    for (var i = 0; i < 8; i++) {
      final angle = i * math.pi / 4;
      canvas.drawLine(
        Offset(89, 72),
        Offset(89 + math.cos(angle) * 23, 72 + math.sin(angle) * 23),
        Paint()
          ..color = const Color(0xFF8292A4)
          ..strokeWidth = 2,
      );
    }
    canvas.drawRect(
      const Rect.fromLTWH(132, 48, 25, 48),
      Paint()..color = const Color(0xFF2C3948),
    );
  }

  void _paintCooling(Canvas canvas) {
    final plate = RRect.fromRectAndRadius(
      const Rect.fromLTWH(35, 31, 140, 84),
      const Radius.circular(12),
    );
    canvas.drawRRect(plate, Paint()..color = const Color(0xFF17202B));
    canvas.drawRRect(
      plate,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    for (final center in const [Offset(78, 73), Offset(132, 73)]) {
      canvas.drawCircle(center, 30, Paint()..color = const Color(0xFF0D141D));
      canvas.drawCircle(
        center,
        27,
        Paint()
          ..color = accent.withValues(alpha: .7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      for (var i = 0; i < 6; i++) {
        final angle = i * math.pi / 3;
        canvas.drawLine(
          center,
          center + Offset(math.cos(angle) * 22, math.sin(angle) * 22),
          Paint()
            ..color = const Color(0xFF8292A4)
            ..strokeWidth = 2,
        );
      }
    }
  }

  void _paintPortsAndCooling(Canvas canvas) {
    // Drop shadow
    canvas.drawOval(
      const Rect.fromLTWH(25, 120, 160, 14),
      Paint()..color = const Color(0x261E2F48),
    );

    // Rear Chassis Backplate
    final chassis = RRect.fromRectAndRadius(
      const Rect.fromLTWH(20, 28, 170, 92),
      const Radius.circular(10),
    );
    canvas.drawRRect(chassis, Paint()..color = const Color(0xFF11141B));
    canvas.drawRRect(
      chassis,
      Paint()
        ..color = const Color(0xFF262C36)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    // Dual Exhaust Thermal Vents (Left & Right)
    for (final x in [26.0, 142.0]) {
      final ventRect = Rect.fromLTWH(x, 34, 42, 38);
      canvas.drawRRect(
        RRect.fromRectAndRadius(ventRect, const Radius.circular(6)),
        Paint()..color = const Color(0xFF090B0E),
      );
      // Copper heatsink fins
      final finPaint = Paint()
        ..color = const Color(0xFFC86428)
        ..strokeWidth = 1.4;
      for (double fx = x + 4; fx < x + 38; fx += 3.5) {
        canvas.drawLine(Offset(fx, 36), Offset(fx, 70), finPaint);
      }
      // Vent grill frame
      canvas.drawRRect(
        RRect.fromRectAndRadius(ventRect, const Radius.circular(6)),
        Paint()
          ..color = accent.withValues(alpha: .5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }

    // Center I/O Panel
    final ioRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(73, 34, 64, 48),
      const Radius.circular(6),
    );
    canvas.drawRRect(ioRect, Paint()..color = const Color(0xFF1B202A));

    // DC-in power port
    canvas.drawCircle(
      const Offset(82, 44),
      4.5,
      Paint()..color = const Color(0xFFD97706),
    );
    canvas.drawCircle(const Offset(82, 44), 2, Paint()..color = Colors.black);

    // HDMI 2.1 Port
    final hdmiPath = Path()
      ..moveTo(93, 41)
      ..lineTo(105, 41)
      ..lineTo(103, 48)
      ..lineTo(95, 48)
      ..close();
    canvas.drawPath(hdmiPath, Paint()..color = const Color(0xFFCA8A04));

    // RJ45 Ethernet Port
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(111, 40, 11, 9),
        const Radius.circular(2),
      ),
      Paint()..color = const Color(0xFF475569),
    );
    canvas.drawCircle(
      const Offset(120, 38),
      1,
      Paint()..color = const Color(0xFF10B981),
    ); // Green LED

    // USB-C Thunderbolt 4 (High Speed with accent glow)
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(79, 58, 12, 6),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0xFF0F172A),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(81, 60, 8, 2),
        const Radius.circular(1),
      ),
      Paint()..color = accent,
    );

    // USB-A 3.2 Gen 2 (Blue connector)
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(96, 56, 11, 9),
        const Radius.circular(2),
      ),
      Paint()..color = const Color(0xFF0284C7),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(111, 56, 11, 9),
        const Radius.circular(2),
      ),
      Paint()..color = const Color(0xFF0284C7),
    );

    // Audio Combo Jack
    canvas.drawCircle(
      const Offset(129, 61),
      3.5,
      Paint()..color = const Color(0xFF334155),
    );
    canvas.drawCircle(
      const Offset(129, 61),
      1.5,
      Paint()..color = Colors.black,
    );

    // Technical specifications banner line
    canvas.drawLine(
      const Offset(24, 100),
      const Offset(186, 100),
      Paint()
        ..color = accent.withValues(alpha: .6)
        ..strokeWidth = 1.5,
    );
    for (double dot = 30; dot < 180; dot += 14) {
      canvas.drawCircle(
        Offset(dot, 107),
        1.2,
        Paint()..color = const Color(0xFF64748B),
      );
    }
  }

  void _paintLaptop(Canvas canvas, bool gaming) {
    canvas.drawOval(
      const Rect.fromLTWH(34, 120, 151, 13),
      Paint()..color = const Color(0x1C1E2F48),
    );
    final back = Path()
      ..moveTo(48, 17)
      ..lineTo(170, 26)
      ..lineTo(162, 104)
      ..lineTo(54, 95)
      ..close();
    canvas.drawPath(back, Paint()..color = const Color(0xFF11141B));
    final screen = Path()
      ..moveTo(53, 23)
      ..lineTo(165, 31)
      ..lineTo(158, 96)
      ..lineTo(59, 89)
      ..close();
    canvas.drawPath(
      screen,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gaming
              ? [const Color(0xFF17113D), accent, const Color(0xFF0B6DA3)]
              : [const Color(0xFF08182B), const Color(0xFF2679A7), accent],
          stops: const [0, .54, 1],
        ).createShader(const Rect.fromLTWH(53, 23, 112, 74)),
    );
    canvas.save();
    canvas.clipPath(screen);
    final beamPaint = Paint()
      ..color = Colors.white.withValues(alpha: gaming ? .18 : .12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = gaming ? 8 : 4;
    for (var index = 0; index < 4; index++) {
      canvas.drawArc(
        Rect.fromCircle(center: const Offset(106, 73), radius: 15 + index * 13),
        -math.pi * .75,
        math.pi * 1.2,
        false,
        beamPaint,
      );
    }
    canvas.drawPath(
      Path()
        ..moveTo(47, 92)
        ..lineTo(96, 50)
        ..lineTo(118, 102),
      Paint()
        ..color = Colors.white.withValues(alpha: .16)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9,
    );
    canvas.restore();

    final deck = Path()
      ..moveTo(53, 96)
      ..lineTo(162, 104)
      ..lineTo(192, 123)
      ..lineTo(53, 114)
      ..lineTo(23, 101)
      ..close();
    canvas.drawPath(deck, Paint()..color = const Color(0xFF282B31));
    final keyboard = Path()
      ..moveTo(61, 100)
      ..lineTo(154, 106)
      ..lineTo(171, 116)
      ..lineTo(66, 110)
      ..lineTo(44, 102)
      ..close();
    canvas.drawPath(keyboard, Paint()..color = const Color(0xFF11151A));
    if (gaming) {
      for (var row = 0; row < 3; row++) {
        canvas.drawLine(
          Offset(57 + row * 4, 102 + row * 3),
          Offset(160 + row * 5, 109 + row * 3),
          Paint()
            ..color = _accentColors[(variant + row) % _accentColors.length]
            ..strokeWidth = 1.2,
        );
      }
    }
    canvas.drawLine(
      const Offset(53, 114),
      const Offset(192, 123),
      Paint()
        ..color = gaming ? accent : const Color(0xFF6C737E)
        ..strokeWidth = 2,
    );
  }

  void _paintTower(Canvas canvas) {
    canvas.drawOval(
      const Rect.fromLTWH(55, 125, 102, 11),
      Paint()..color = const Color(0x261E2F48),
    );
    final body = RRect.fromRectAndRadius(
      const Rect.fromLTWH(68, 10, 75, 119),
      const Radius.circular(5),
    );
    canvas.drawRRect(
      body,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF333943), Color(0xFF090B10)],
        ).createShader(body.outerRect),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(75, 17, 52, 101),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0xFF121720),
    );
    for (final center in [const Offset(101, 49), const Offset(101, 88)]) {
      canvas.drawCircle(
        center,
        16,
        Paint()
          ..shader = RadialGradient(
            colors: [const Color(0xFF0E1118), accent, const Color(0xFF121720)],
            stops: const [.25, .7, 1],
          ).createShader(Rect.fromCircle(center: center, radius: 16)),
      );
      canvas.drawCircle(
        center,
        8,
        Paint()
          ..color = const Color(0xFF171B23)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
    canvas.drawCircle(const Offset(134, 21), 2, Paint()..color = accent);
  }

  void _paintGraphicsCard(Canvas canvas) {
    canvas.save();
    canvas.translate(16, 26);
    final body = RRect.fromRectAndRadius(
      const Rect.fromLTWH(5, 14, 172, 83),
      const Radius.circular(10),
    );
    canvas.drawRRect(
      body,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF252D35),
            accent.withValues(alpha: .85),
            const Color(0xFF11151A),
          ],
        ).createShader(body.outerRect),
    );
    for (final center in [const Offset(59, 55), const Offset(124, 55)]) {
      canvas.drawCircle(center, 27, Paint()..color = const Color(0xFF0C1015));
      for (var blade = 0; blade < 7; blade++) {
        final angle = blade * math.pi * 2 / 7;
        final point = center + Offset(math.cos(angle), math.sin(angle)) * 15;
        canvas.drawLine(
          center,
          point,
          Paint()
            ..color = const Color(0xFF5A626C)
            ..strokeWidth = 6
            ..strokeCap = StrokeCap.round,
        );
      }
      canvas.drawCircle(center, 5, Paint()..color = accent);
    }
    canvas.drawRect(
      const Rect.fromLTWH(35, 98, 104, 5),
      Paint()..color = const Color(0xFFD5A92D),
    );
    canvas.restore();
  }

  void _paintProcessor(Canvas canvas) {
    canvas.drawOval(
      const Rect.fromLTWH(50, 122, 110, 10),
      Paint()..color = const Color(0x241E2F48),
    );
    canvas.save();
    canvas.translate(105, 70);
    canvas.rotate(-.12);
    final chip = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-46, -46, 92, 92),
      const Radius.circular(7),
    );
    canvas.drawRRect(chip, Paint()..color = const Color(0xFF254F55));
    for (var i = -4; i <= 4; i++) {
      canvas.drawLine(
        Offset(i * 9, -51),
        Offset(i * 9, -44),
        Paint()
          ..color = const Color(0xFFD6B64A)
          ..strokeWidth = 2,
      );
      canvas.drawLine(
        Offset(i * 9, 44),
        Offset(i * 9, 51),
        Paint()
          ..color = const Color(0xFFD6B64A)
          ..strokeWidth = 2,
      );
      canvas.drawLine(
        Offset(-51, i * 9),
        Offset(-44, i * 9),
        Paint()
          ..color = const Color(0xFFD6B64A)
          ..strokeWidth = 2,
      );
      canvas.drawLine(
        Offset(44, i * 9),
        Offset(51, i * 9),
        Paint()
          ..color = const Color(0xFFD6B64A)
          ..strokeWidth = 2,
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-33, -33, 66, 66),
        const Radius.circular(4),
      ),
      Paint()
        ..shader = LinearGradient(
          colors: [const Color(0xFFE5E7E7), accent.withValues(alpha: .75)],
        ).createShader(const Rect.fromLTWH(-33, -33, 66, 66)),
    );
    final label = TextPainter(
      text: const TextSpan(
        text: 'RYZEN\n7',
        style: TextStyle(
          color: Color(0xFF182128),
          fontSize: 14,
          fontWeight: FontWeight.w800,
          height: 1.05,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    )..layout();
    label.paint(canvas, Offset(-label.width / 2, -label.height / 2));
    label.dispose();
    canvas.restore();
  }

  void _paintKeyboard(Canvas canvas) {
    final body = Path()
      ..moveTo(21, 45)
      ..lineTo(185, 56)
      ..lineTo(174, 116)
      ..lineTo(13, 101)
      ..close();
    canvas.drawPath(body, Paint()..color = const Color(0xFF171B22));
    for (var row = 0; row < 5; row++) {
      for (var col = 0; col < 12; col++) {
        final x = 23 + col * 12.6 + row * -.8;
        final y = 52 + row * 10.3;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, 9.5, 7),
            const Radius.circular(1),
          ),
          Paint()
            ..color =
                _accentColors[(row + col + variant) % _accentColors.length]
                    .withValues(alpha: .8),
        );
      }
    }
    canvas.drawLine(
      const Offset(13, 102),
      const Offset(174, 117),
      Paint()
        ..color = accent
        ..strokeWidth = 2,
    );
  }

  void _paintMouse(Canvas canvas) {
    final shadow = Paint()..color = const Color(0x241E2F48);
    canvas.drawOval(const Rect.fromLTWH(61, 121, 91, 11), shadow);
    final body = Path()
      ..moveTo(103, 17)
      ..cubicTo(71, 17, 62, 49, 66, 88)
      ..cubicTo(69, 120, 89, 128, 106, 125)
      ..cubicTo(132, 121, 146, 99, 144, 66)
      ..cubicTo(142, 35, 127, 17, 103, 17)
      ..close();
    canvas.drawPath(
      body,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF444B55),
            const Color(0xFF11151A),
            accent.withValues(alpha: .75),
          ],
        ).createShader(const Rect.fromLTWH(62, 17, 83, 111)),
    );
    canvas.drawLine(
      const Offset(104, 18),
      const Offset(104, 64),
      Paint()..color = const Color(0xFF818995),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(99, 40, 10, 21),
        const Radius.circular(5),
      ),
      Paint()..color = accent,
    );
    canvas.drawLine(
      const Offset(71, 91),
      const Offset(136, 82),
      Paint()
        ..color = accent.withValues(alpha: .8)
        ..strokeWidth = 2,
    );
  }

  void _paintHeadset(Canvas canvas) {
    final band = Paint()
      ..color = const Color(0xFF212731)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 16
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      const Rect.fromLTWH(49, 15, 112, 106),
      math.pi,
      math.pi,
      false,
      band,
    );
    canvas.drawArc(
      const Rect.fromLTWH(58, 25, 94, 88),
      math.pi,
      math.pi,
      false,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    for (final rect in [
      const Rect.fromLTWH(40, 70, 38, 57),
      const Rect.fromLTWH(132, 70, 38, 57),
    ]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(13)),
        Paint()..color = const Color(0xFF171C24),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect.deflate(6), const Radius.circular(10)),
        Paint()..color = accent.withValues(alpha: .7),
      );
    }
    canvas.drawArc(
      const Rect.fromLTWH(126, 98, 41, 28),
      0,
      math.pi * .75,
      false,
      Paint()
        ..color = const Color(0xFF1B2028)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );
  }

  @override
  bool shouldRepaint(covariant _ProductArtworkPainter oldDelegate) =>
      oldDelegate.visual != visual ||
      oldDelegate.variant != variant ||
      oldDelegate.angleIndex != angleIndex;
}
