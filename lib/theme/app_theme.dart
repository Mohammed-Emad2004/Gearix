import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'design_tokens.dart';
import 'gearix_shapes.dart';

/// Custom Gearix ThemeExtension containing brand tokens for dark and light modes.
class GearixColors extends ThemeExtension<GearixColors> {
  const GearixColors({
    required this.background,
    required this.surface,
    required this.card,
    required this.primary,
    required this.secondary,
    required this.accent,
    required this.glow,
    required this.textPrimary,
    required this.textSecondary,
    required this.border,
    required this.success,
    required this.error,
    required this.warning,
    required this.brandGradient,
    required this.buttonGradient,
    required this.cardGradient,
    required this.subtleFill,
  });

  final Color background;
  final Color surface;
  final Color card;
  final Color primary;
  final Color secondary;
  final Color accent;
  final Color glow;
  final Color textPrimary;
  final Color textSecondary;
  final Color border;
  final Color success;
  final Color error;
  final Color warning;
  final LinearGradient brandGradient;
  final LinearGradient buttonGradient;
  final LinearGradient cardGradient;
  final Color subtleFill;

  static const dark = GearixColors(
    background: Color(0xFF0A0F1A),
    surface: Color(0xFF111827),
    card: Color(0xFF151E2E),
    primary: Color(0xFF15B8FF),
    secondary: Color(0xFF3B82F6),
    accent: Color(0xFF00D8FF),
    glow: Color(0xFF00D8FF),
    textPrimary: Color(0xFFF8FAFC),
    textSecondary: Color(0xFFAEB8C7),
    border: Color(0xFF243047),
    success: Color(0xFF22C55E),
    error: Color(0xFFEF4444),
    warning: Color(0xFFF59E0B),
    brandGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF070B14), Color(0xFF0D182E), Color(0xFF0D2A4F)],
    ),
    buttonGradient: LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: [Color(0xFF0F6DFF), Color(0xFF15B8FF)],
    ),
    cardGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF151E2E), Color(0xFF111827)],
    ),
    subtleFill: Color(0xFF1E293B),
  );

  static const light = GearixColors(
    background: Color(0xFFF5F8FC),
    surface: Color(0xFFFFFFFF),
    card: Color(0xFFFFFFFF),
    primary: Color(0xFF0F6DFF),
    secondary: Color(0xFF15B8FF),
    accent: Color(0xFF0EA5E9),
    glow: Color(0xFF15B8FF),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF475569),
    border: Color(0xFFD9E2EC),
    success: Color(0xFF16A34A),
    error: Color(0xFFDC2626),
    warning: Color(0xFFD97706),
    brandGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF0F6DFF), Color(0xFF1389ED), Color(0xFF15B8FF)],
    ),
    buttonGradient: LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: [Color(0xFF0F6DFF), Color(0xFF15B8FF)],
    ),
    cardGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFFFFFFFF), Color(0xFFF8FAFC)],
    ),
    subtleFill: Color(0xFFEEF2F6),
  );

  @override
  GearixColors copyWith({
    Color? background,
    Color? surface,
    Color? card,
    Color? primary,
    Color? secondary,
    Color? accent,
    Color? glow,
    Color? textPrimary,
    Color? textSecondary,
    Color? border,
    Color? success,
    Color? error,
    Color? warning,
    LinearGradient? brandGradient,
    LinearGradient? buttonGradient,
    LinearGradient? cardGradient,
    Color? subtleFill,
  }) {
    return GearixColors(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      card: card ?? this.card,
      primary: primary ?? this.primary,
      secondary: secondary ?? this.secondary,
      accent: accent ?? this.accent,
      glow: glow ?? this.glow,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      border: border ?? this.border,
      success: success ?? this.success,
      error: error ?? this.error,
      warning: warning ?? this.warning,
      brandGradient: brandGradient ?? this.brandGradient,
      buttonGradient: buttonGradient ?? this.buttonGradient,
      cardGradient: cardGradient ?? this.cardGradient,
      subtleFill: subtleFill ?? this.subtleFill,
    );
  }

  @override
  GearixColors lerp(ThemeExtension<GearixColors>? other, double t) {
    if (other is! GearixColors) return this;
    return GearixColors(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      card: Color.lerp(card, other.card, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      secondary: Color.lerp(secondary, other.secondary, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      glow: Color.lerp(glow, other.glow, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      border: Color.lerp(border, other.border, t)!,
      success: Color.lerp(success, other.success, t)!,
      error: Color.lerp(error, other.error, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      brandGradient: LinearGradient.lerp(
        brandGradient,
        other.brandGradient,
        t,
      )!,
      buttonGradient: LinearGradient.lerp(
        buttonGradient,
        other.buttonGradient,
        t,
      )!,
      cardGradient: LinearGradient.lerp(cardGradient, other.cardGradient, t)!,
      subtleFill: Color.lerp(subtleFill, other.subtleFill, t)!,
    );
  }
}

/// Helper extension on BuildContext to quickly access Gearix tokens and theme helpers.
extension GearixThemeX on BuildContext {
  ThemeData get theme => Theme.of(this);
  ColorScheme get colorScheme => Theme.of(this).colorScheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
  GearixColors get gearix =>
      Theme.of(this).extension<GearixColors>() ??
      (isDark ? GearixColors.dark : GearixColors.light);
}

/// Central AppTheme generator for both Light and Dark modes.
abstract final class AppTheme {
  static const _fontFamily = 'GearixSans';

  static ThemeData get light {
    final tokens = GearixColors.light;
    const rounded = GearixCutBorder(radius: 10, cut: 12);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      fontFamily: _fontFamily,
      fontFamilyFallback: const ['GearixArabic'],
      scaffoldBackgroundColor: tokens.background,
      colorScheme: ColorScheme.light(
        primary: tokens.primary,
        onPrimary: Colors.white,
        secondary: tokens.secondary,
        onSecondary: Colors.white,
        tertiary: tokens.accent,
        surface: tokens.surface,
        onSurface: tokens.textPrimary,
        error: tokens.error,
        outline: tokens.border,
        surfaceContainerHighest: tokens.subtleFill,
      ),
      extensions: <ThemeExtension<dynamic>>[tokens],
      textTheme: TextTheme(
        displaySmall: TextStyle(
          fontSize: 30,
          height: 1.12,
          fontWeight: FontWeight.w700,
          color: tokens.textPrimary,
          letterSpacing: -0.5,
        ),
        headlineLarge: TextStyle(
          fontSize: 26,
          height: 1.18,
          fontWeight: FontWeight.w700,
          color: tokens.textPrimary,
          letterSpacing: -0.3,
        ),
        headlineMedium: TextStyle(
          fontSize: 22,
          height: 1.2,
          fontWeight: FontWeight.w600,
          color: tokens.textPrimary,
        ),
        headlineSmall: TextStyle(
          fontSize: 20,
          height: 1.2,
          fontWeight: FontWeight.w600,
          color: tokens.textPrimary,
        ),
        titleLarge: TextStyle(
          fontSize: 18,
          height: 1.25,
          fontWeight: FontWeight.w600,
          color: tokens.textPrimary,
        ),
        titleMedium: TextStyle(
          fontSize: 16,
          height: 1.25,
          fontWeight: FontWeight.w600,
          color: tokens.textPrimary,
        ),
        bodyLarge: TextStyle(
          fontSize: 15,
          height: 1.4,
          fontWeight: FontWeight.w400,
          color: tokens.textPrimary,
        ),
        bodyMedium: TextStyle(
          fontSize: 14,
          height: 1.4,
          fontWeight: FontWeight.w400,
          color: tokens.textPrimary,
        ),
        bodySmall: TextStyle(
          fontSize: 12,
          height: 1.35,
          fontWeight: FontWeight.w400,
          color: tokens.textSecondary,
        ),
        labelLarge: TextStyle(
          fontSize: 15,
          height: 1.1,
          fontWeight: FontWeight.w600,
          color: Colors.white,
          letterSpacing: 0.2,
        ),
        labelMedium: TextStyle(
          fontSize: 13,
          height: 1.1,
          fontWeight: FontWeight.w600,
          color: tokens.primary,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: tokens.textPrimary,
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          fontFamily: _fontFamily,
          color: Colors.white,
          fontSize: 20,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
        ),
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.card,
        hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 14,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: tokens.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: tokens.primary, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: tokens.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: tokens.error, width: 1.8),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(132, 46),
          backgroundColor: tokens.primary,
          foregroundColor: Colors.white,
          elevation: 2,
          shape: rounded,
          textStyle: const TextStyle(
            fontFamily: _fontFamily,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(132, 46),
          foregroundColor: tokens.primary,
          side: BorderSide(color: tokens.primary, width: 1.4),
          shape: rounded,
        ),
      ),
      textButtonTheme: _textButtonTheme(tokens),
      iconButtonTheme: _iconButtonTheme(tokens),
      checkboxTheme: _checkboxTheme(tokens),
      radioTheme: _radioTheme(tokens),
      listTileTheme: _listTileTheme(tokens),
      cardTheme: CardThemeData(
        color: tokens.card,
        surfaceTintColor: Colors.transparent,
        elevation: 2,
        shadowColor: Colors.black.withValues(alpha: 0.08),
        shape: GearixCutBorder(
          radius: 12,
          cut: 14,
          side: BorderSide(color: tokens.border, width: 1),
        ),
      ),
      dividerTheme: DividerThemeData(color: tokens.border, thickness: 1),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: tokens.surface,
        indicatorColor: tokens.primary.withValues(alpha: 0.12),
        elevation: 8,
        height: 68,
      ),
      snackBarTheme: _snackBarTheme(tokens, isDark: false),
      chipTheme: _chipTheme(tokens),
      bottomSheetTheme: _bottomSheetTheme(tokens),
      dialogTheme: _dialogTheme(tokens),
      tooltipTheme: _tooltipTheme(tokens),
      scrollbarTheme: _scrollbarTheme(tokens),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: tokens.primary,
        linearTrackColor: tokens.subtleFill,
        circularTrackColor: tokens.subtleFill,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: tokens.primary,
        selectionColor: tokens.primary.withValues(alpha: 0.24),
        selectionHandleColor: tokens.primary,
      ),
      switchTheme: _switchTheme(tokens),
      visualDensity: VisualDensity.standard,
    );
  }

  static ThemeData get dark {
    final tokens = GearixColors.dark;
    const rounded = GearixCutBorder(radius: 10, cut: 12);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: _fontFamily,
      fontFamilyFallback: const ['GearixArabic'],
      scaffoldBackgroundColor: tokens.background,
      colorScheme: ColorScheme.dark(
        primary: tokens.primary,
        onPrimary: tokens.background,
        secondary: tokens.secondary,
        onSecondary: Colors.white,
        tertiary: tokens.accent,
        surface: tokens.surface,
        onSurface: tokens.textPrimary,
        error: tokens.error,
        outline: tokens.border,
        surfaceContainerHighest: tokens.subtleFill,
      ),
      extensions: <ThemeExtension<dynamic>>[tokens],
      textTheme: TextTheme(
        displaySmall: TextStyle(
          fontSize: 30,
          height: 1.12,
          fontWeight: FontWeight.w700,
          color: tokens.textPrimary,
          letterSpacing: -0.5,
        ),
        headlineLarge: TextStyle(
          fontSize: 26,
          height: 1.18,
          fontWeight: FontWeight.w700,
          color: tokens.textPrimary,
          letterSpacing: -0.3,
        ),
        headlineMedium: TextStyle(
          fontSize: 22,
          height: 1.2,
          fontWeight: FontWeight.w600,
          color: tokens.textPrimary,
        ),
        headlineSmall: TextStyle(
          fontSize: 20,
          height: 1.2,
          fontWeight: FontWeight.w600,
          color: tokens.textPrimary,
        ),
        titleLarge: TextStyle(
          fontSize: 18,
          height: 1.25,
          fontWeight: FontWeight.w600,
          color: tokens.textPrimary,
        ),
        titleMedium: TextStyle(
          fontSize: 16,
          height: 1.25,
          fontWeight: FontWeight.w600,
          color: tokens.textPrimary,
        ),
        bodyLarge: TextStyle(
          fontSize: 15,
          height: 1.4,
          fontWeight: FontWeight.w400,
          color: tokens.textPrimary,
        ),
        bodyMedium: TextStyle(
          fontSize: 14,
          height: 1.4,
          fontWeight: FontWeight.w400,
          color: tokens.textPrimary,
        ),
        bodySmall: TextStyle(
          fontSize: 12,
          height: 1.35,
          fontWeight: FontWeight.w400,
          color: tokens.textSecondary,
        ),
        labelLarge: TextStyle(
          fontSize: 15,
          height: 1.1,
          fontWeight: FontWeight.w600,
          color: Colors.white,
          letterSpacing: 0.2,
        ),
        labelMedium: TextStyle(
          fontSize: 13,
          height: 1.1,
          fontWeight: FontWeight.w600,
          color: tokens.primary,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: tokens.textPrimary,
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          fontFamily: _fontFamily,
          color: Colors.white,
          fontSize: 20,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
        ),
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.card,
        hintStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 14),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 14,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: tokens.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: tokens.primary, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: tokens.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: tokens.error, width: 1.8),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(132, 46),
          backgroundColor: tokens.primary,
          foregroundColor: const Color(0xFF0A0F1A),
          elevation: 4,
          shape: rounded,
          textStyle: const TextStyle(
            fontFamily: _fontFamily,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(132, 46),
          foregroundColor: tokens.primary,
          side: BorderSide(color: tokens.primary, width: 1.4),
          shape: rounded,
        ),
      ),
      textButtonTheme: _textButtonTheme(tokens),
      iconButtonTheme: _iconButtonTheme(tokens),
      checkboxTheme: _checkboxTheme(tokens),
      radioTheme: _radioTheme(tokens),
      listTileTheme: _listTileTheme(tokens),
      cardTheme: CardThemeData(
        color: tokens.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shadowColor: Colors.black.withValues(alpha: 0.4),
        shape: GearixCutBorder(
          radius: 12,
          cut: 14,
          side: BorderSide(color: tokens.border, width: 1),
        ),
      ),
      dividerTheme: DividerThemeData(color: tokens.border, thickness: 1),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: tokens.surface,
        indicatorColor: tokens.primary.withValues(alpha: 0.2),
        elevation: 12,
        height: 68,
      ),
      snackBarTheme: _snackBarTheme(tokens, isDark: true),
      chipTheme: _chipTheme(tokens),
      bottomSheetTheme: _bottomSheetTheme(tokens),
      dialogTheme: _dialogTheme(tokens),
      tooltipTheme: _tooltipTheme(tokens),
      scrollbarTheme: _scrollbarTheme(tokens),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: tokens.primary,
        linearTrackColor: tokens.subtleFill,
        circularTrackColor: tokens.subtleFill,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: tokens.primary,
        selectionColor: tokens.primary.withValues(alpha: 0.24),
        selectionHandleColor: tokens.primary,
      ),
      switchTheme: _switchTheme(tokens),
      visualDensity: VisualDensity.standard,
    );
  }

  static SnackBarThemeData _snackBarTheme(
    GearixColors tokens, {
    required bool isDark,
  }) {
    return SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: isDark
          ? const Color(0xFF172235)
          : const Color(0xFF101B2D),
      contentTextStyle: const TextStyle(
        color: Colors.white,
        fontFamily: _fontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w500,
      ),
      actionTextColor: tokens.accent,
      elevation: 10,
      insetPadding: const EdgeInsets.all(GearixSpacing.md),
      shape: const GearixCutBorder(radius: 10, cut: 12),
    );
  }

  static TextButtonThemeData _textButtonTheme(GearixColors tokens) {
    return TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: tokens.primary,
        minimumSize: const Size(44, 44),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        textStyle: const TextStyle(
          fontFamily: _fontFamily,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(GearixRadius.small),
        ),
      ),
    );
  }

  static IconButtonThemeData _iconButtonTheme(GearixColors tokens) {
    return IconButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStatePropertyAll(tokens.textPrimary),
        overlayColor: WidgetStatePropertyAll(
          tokens.primary.withValues(alpha: 0.12),
        ),
        minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(GearixRadius.small),
          ),
        ),
      ),
    );
  }

  static CheckboxThemeData _checkboxTheme(GearixColors tokens) {
    return CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) {
        return states.contains(WidgetState.selected)
            ? tokens.primary
            : Colors.transparent;
      }),
      checkColor: const WidgetStatePropertyAll(Colors.white),
      side: BorderSide(color: tokens.border, width: 1.4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(GearixSpacing.xxs),
      ),
    );
  }

  static RadioThemeData _radioTheme(GearixColors tokens) {
    return RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) {
        return states.contains(WidgetState.selected)
            ? tokens.primary
            : tokens.textSecondary;
      }),
    );
  }

  static ListTileThemeData _listTileTheme(GearixColors tokens) {
    return ListTileThemeData(
      iconColor: tokens.primary,
      textColor: tokens.textPrimary,
      subtitleTextStyle: TextStyle(
        color: tokens.textSecondary,
        fontFamily: _fontFamily,
        fontSize: 13,
        height: 1.35,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(GearixRadius.medium),
      ),
    );
  }

  static ChipThemeData _chipTheme(GearixColors tokens) {
    return ChipThemeData(
      backgroundColor: tokens.subtleFill,
      selectedColor: tokens.primary.withValues(alpha: 0.18),
      disabledColor: tokens.subtleFill.withValues(alpha: 0.5),
      side: BorderSide(color: tokens.border),
      labelStyle: TextStyle(
        color: tokens.textPrimary,
        fontFamily: _fontFamily,
        fontWeight: FontWeight.w600,
      ),
      secondaryLabelStyle: TextStyle(
        color: tokens.primary,
        fontFamily: _fontFamily,
        fontWeight: FontWeight.w700,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(GearixRadius.small),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
    );
  }

  static BottomSheetThemeData _bottomSheetTheme(GearixColors tokens) {
    return BottomSheetThemeData(
      backgroundColor: tokens.surface,
      modalBackgroundColor: tokens.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      modalElevation: 18,
      showDragHandle: true,
      dragHandleColor: tokens.border,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(GearixRadius.large),
        ),
      ),
    );
  }

  static DialogThemeData _dialogTheme(GearixColors tokens) {
    return DialogThemeData(
      backgroundColor: tokens.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 16,
      shape: GearixCutBorder(
        radius: GearixRadius.large,
        cut: 18,
        side: BorderSide(color: tokens.border),
      ),
      titleTextStyle: TextStyle(
        color: tokens.textPrimary,
        fontFamily: _fontFamily,
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
      contentTextStyle: TextStyle(
        color: tokens.textSecondary,
        fontFamily: _fontFamily,
        fontSize: 14,
        height: 1.45,
      ),
    );
  }

  static TooltipThemeData _tooltipTheme(GearixColors tokens) {
    return TooltipThemeData(
      decoration: BoxDecoration(
        color: tokens.textPrimary,
        borderRadius: BorderRadius.circular(GearixRadius.small),
      ),
      textStyle: TextStyle(color: tokens.background, fontSize: 12),
      waitDuration: const Duration(milliseconds: 450),
    );
  }

  static ScrollbarThemeData _scrollbarTheme(GearixColors tokens) {
    return ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(
        tokens.primary.withValues(alpha: 0.55),
      ),
      trackColor: WidgetStatePropertyAll(
        tokens.subtleFill.withValues(alpha: 0.45),
      ),
      radius: const Radius.circular(GearixRadius.pill),
      thickness: const WidgetStatePropertyAll(5),
    );
  }

  static SwitchThemeData _switchTheme(GearixColors tokens) {
    return SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        return states.contains(WidgetState.selected)
            ? Colors.white
            : tokens.textSecondary;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        return states.contains(WidgetState.selected)
            ? tokens.primary
            : tokens.subtleFill;
      }),
      trackOutlineColor: WidgetStatePropertyAll(tokens.border),
    );
  }
}
