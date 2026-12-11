import 'package:material_ui/material_ui.dart';

/// Shared layout, spacing, and motion primitives for every Gearix surface.
abstract final class GearixSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;
}

abstract final class GearixRadius {
  static const double small = 8;
  static const double medium = 12;
  static const double large = 18;
  static const double pill = 999;
}

abstract final class GearixBreakpoints {
  static const double compact = 600;
  static const double medium = 900;
  static const double expanded = 1200;
  static const double maxContent = 1280;

  static double pagePadding(double width) {
    if (width >= expanded) return 32;
    if (width >= compact) return 24;
    return 16;
  }

  static int productColumns(double width) {
    if (width >= expanded) return 5;
    if (width >= medium) return 4;
    if (width >= compact) return 3;
    return 2;
  }
}

abstract final class GearixMotion {
  static const Duration instant = Duration(milliseconds: 120);
  static const Duration quick = Duration(milliseconds: 160);
  static const Duration hover = Duration(milliseconds: 180);
  static const Duration feedback = Duration(milliseconds: 220);
  static const Duration standard = Duration(milliseconds: 260);
  static const Duration reveal = Duration(milliseconds: 320);
  static const Duration expressive = Duration(milliseconds: 420);
  static const Duration stagger = Duration(milliseconds: 45);
  static const Duration maxStagger = Duration(milliseconds: 180);
  static const double hoverLift = 3;
  static const double pressScale = .985;
  static const Curve entrance = Curves.easeOutCubic;
  static const Curve exit = Curves.easeInCubic;
  static const Curve emphasized = Curves.easeInOutCubicEmphasized;

  static Duration adaptive(BuildContext context, Duration duration) =>
      MediaQuery.maybeOf(context)?.disableAnimations ?? false
      ? Duration.zero
      : duration;
}

extension GearixMediaX on BuildContext {
  bool get reduceMotion => MediaQuery.maybeOf(this)?.disableAnimations ?? false;

  double get viewportWidth => MediaQuery.sizeOf(this).width;

  double get adaptivePagePadding =>
      GearixBreakpoints.pagePadding(MediaQuery.sizeOf(this).width);
}
