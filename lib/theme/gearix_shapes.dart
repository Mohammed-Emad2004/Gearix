import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Signature Gearix geometry: a rounded rectangle with one or more corners
/// sliced off at 45°, evoking machined aluminium edges and PCB chamfers.
///
/// Unlike [BeveledRectangleBorder], this border can cut a single corner so the
/// chamfer reads as an intentional design accent rather than a symmetric gimmick.
class GearixCutBorder extends OutlinedBorder {
  const GearixCutBorder({
    this.radius = 12,
    this.cut = 14,
    this.cutTopRight = true,
    this.cutBottomLeft = false,
    super.side = BorderSide.none,
  });

  /// Radius applied to the corners that are *not* chamfered.
  final double radius;

  /// Size of the 45° chamfer applied to the cut corners.
  final double cut;

  final bool cutTopRight;
  final bool cutBottomLeft;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.width);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect.deflate(side.width), textDirection: textDirection);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final shortest = math.min(rect.width, rect.height);
    final r = radius.clamp(0.0, shortest * 0.5);
    final c = cut.clamp(0.0, shortest * 0.5);
    final path = Path()
      ..moveTo(rect.left + r, rect.top)
      ..lineTo(cutTopRight ? rect.right - c : rect.right - r, rect.top);
    if (cutTopRight) {
      path.lineTo(rect.right, rect.top + c);
    } else {
      path.arcToPoint(
        Offset(rect.right, rect.top + r),
        radius: Radius.circular(r),
      );
    }
    path.lineTo(rect.right, rect.bottom - r);
    path.arcToPoint(
      Offset(rect.right - r, rect.bottom),
      radius: Radius.circular(r),
    );
    if (cutBottomLeft) {
      path
        ..lineTo(rect.left + c, rect.bottom)
        ..lineTo(rect.left, rect.bottom - c);
    } else {
      path.lineTo(rect.left + r, rect.bottom);
      path.arcToPoint(
        Offset(rect.left, rect.bottom - r),
        radius: Radius.circular(r),
      );
    }
    path.lineTo(rect.left, rect.top + r);
    path.arcToPoint(
      Offset(rect.left + r, rect.top),
      radius: Radius.circular(r),
    );
    path.close();
    return path;
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none || side.width == 0) return;
    canvas.drawPath(
      getOuterPath(rect, textDirection: textDirection),
      side.toPaint(),
    );
  }

  @override
  ShapeBorder scale(double t) => GearixCutBorder(
    radius: radius * t,
    cut: cut * t,
    cutTopRight: cutTopRight,
    cutBottomLeft: cutBottomLeft,
    side: side.scale(t),
  );

  @override
  GearixCutBorder copyWith({
    double? radius,
    double? cut,
    bool? cutTopRight,
    bool? cutBottomLeft,
    BorderSide? side,
  }) {
    return GearixCutBorder(
      radius: radius ?? this.radius,
      cut: cut ?? this.cut,
      cutTopRight: cutTopRight ?? this.cutTopRight,
      cutBottomLeft: cutBottomLeft ?? this.cutBottomLeft,
      side: side ?? this.side,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is GearixCutBorder &&
        other.radius == radius &&
        other.cut == cut &&
        other.cutTopRight == cutTopRight &&
        other.cutBottomLeft == cutBottomLeft &&
        other.side == side;
  }

  @override
  int get hashCode =>
      Object.hash(radius, cut, cutTopRight, cutBottomLeft, side);
}

/// Clips a header so its bottom edge is sliced at 45° on both corners, giving
/// brand surfaces a machined, angular silhouette instead of a soft curve.
class AngularBottomClipper extends CustomClipper<Path> {
  const AngularBottomClipper({this.cut = 18});

  final double cut;

  @override
  Path getClip(Size size) => Path()
    ..moveTo(0, 0)
    ..lineTo(size.width, 0)
    ..lineTo(size.width, size.height - cut)
    ..lineTo(size.width - cut, size.height)
    ..lineTo(cut, size.height)
    ..lineTo(0, size.height - cut)
    ..close();

  @override
  bool shouldReclip(covariant AngularBottomClipper oldClipper) =>
      oldClipper.cut != cut;
}
