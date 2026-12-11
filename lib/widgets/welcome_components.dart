import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';

import '../theme/app_theme.dart';
import '../theme/design_tokens.dart';
import '../theme/gearix_shapes.dart';

/// The shallow curved banner shared by the welcome and collection screens.
class CurvedBrandHeader extends StatelessWidget {
  const CurvedBrandHeader({super.key, this.height = 81});

  final double height;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return ExcludeSemantics(
      child: ClipPath(
        clipper: const _HeaderClipper(),
        child: SizedBox(
          width: double.infinity,
          height: height,
          child: DecoratedBox(
            decoration: BoxDecoration(gradient: gearix.brandGradient),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _HeaderCircuitPainter(
                      color: Colors.white.withValues(alpha: 0.12),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.only(
                    top: MediaQuery.paddingOf(context).top * 0.72,
                    bottom: 8,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.asset(
                            'assets/images/gearix_logo.png',
                            width: 34,
                            height: 34,
                            fit: BoxFit.cover,
                          ),
                        ),
                        const SizedBox(width: GearixSpacing.sm),
                        const Text(
                          'GEARIX',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 2.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HeaderCircuitPainter extends CustomPainter {
  const _HeaderCircuitPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..moveTo(0, size.height * .32)
      ..lineTo(size.width * .18, size.height * .32)
      ..lineTo(size.width * .24, size.height * .62)
      ..lineTo(size.width * .38, size.height * .62)
      ..moveTo(size.width, size.height * .3)
      ..lineTo(size.width * .82, size.height * .3)
      ..lineTo(size.width * .76, size.height * .58)
      ..lineTo(size.width * .63, size.height * .58);
    canvas.drawPath(path, paint);
    canvas.drawCircle(Offset(size.width * .38, size.height * .62), 2.5, paint);
    canvas.drawCircle(Offset(size.width * .63, size.height * .58), 2.5, paint);
  }

  @override
  bool shouldRepaint(covariant _HeaderCircuitPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _HeaderClipper extends CustomClipper<Path> {
  const _HeaderClipper();

  @override
  Path getClip(Size size) {
    const cut = 16.0;
    return Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height - cut)
      ..lineTo(size.width - cut, size.height)
      ..lineTo(cut, size.height)
      ..lineTo(0, size.height - cut)
      ..close();
  }

  @override
  bool shouldReclip(_HeaderClipper oldClipper) => false;
}

class OnboardingPageIndicator extends StatelessWidget {
  const OnboardingPageIndicator({
    super.key,
    required this.currentPage,
    required this.pageCount,
    required this.onPageSelected,
  });

  final int currentPage;
  final int pageCount;
  final ValueChanged<int> onPageSelected;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(pageCount, (index) {
        final isSelected = index == currentPage;
        return Semantics(
          label: context.l10n.corePage(index + 1, pageCount),
          selected: isSelected,
          button: true,
          child: InkResponse(
            onTap: () => onPageSelected(index),
            radius: 22,
            containedInkWell: true,
            highlightShape: BoxShape.circle,
            child: SizedBox(
              width: 32,
              height: 32,
              child: Center(
                child: AnimatedContainer(
                  duration: GearixMotion.adaptive(
                    context,
                    GearixMotion.standard,
                  ),
                  curve: Curves.easeOutCubic,
                  width: isSelected ? 24 : 10,
                  height: 10,
                  decoration: ShapeDecoration(
                    shape: const GearixCutBorder(radius: 2, cut: 3),
                    color: isSelected ? gearix.primary : gearix.border,
                    shadows: isSelected
                        ? [
                            BoxShadow(
                              color: gearix.primary.withValues(alpha: 0.4),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}

class GradientActionButton extends StatelessWidget {
  const GradientActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.width = 145,
  });

  final String label;
  final VoidCallback onPressed;
  final double width;

  @override
  Widget build(BuildContext context) {
    final gearix = context.gearix;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final visualHeight = math.max(42.0, 42 * textScale);
    return LayoutBuilder(
      builder: (context, constraints) {
        return SizedBox(
          width: math.min(
            math.max(0, constraints.maxWidth - 32),
            width * math.max(1, textScale),
          ),
          height: visualHeight + 11,
          child: Semantics(
            button: true,
            label: label,
            onTap: onPressed,
            excludeSemantics: true,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: onPressed,
                customBorder: const GearixCutBorder(radius: 14, cut: 18),
                child: Center(
                  child: Ink(
                    height: visualHeight,
                    decoration: ShapeDecoration(
                      gradient: gearix.buttonGradient,
                      shape: const GearixCutBorder(radius: 14, cut: 18),
                      shadows: [
                        BoxShadow(
                          color: gearix.primary.withValues(alpha: 0.35),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            label.toUpperCase(),
                            maxLines: 1,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              height: 1.1,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
