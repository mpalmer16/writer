import 'package:flutter/material.dart';

@immutable
class ZenThemeColors extends ThemeExtension<ZenThemeColors> {
  const ZenThemeColors({
    required this.background,
    required this.canvas,
    required this.surface,
    required this.surface2,
    required this.border,
    required this.borderSoft,
    required this.text,
    required this.textMuted,
    required this.textFaint,
    required this.accent,
    required this.accent2,
    required this.selection,
    required this.cursor,
  });

  final Color background;
  final Color canvas;
  final Color surface;
  final Color surface2;
  final Color border;
  final Color borderSoft;
  final Color text;
  final Color textMuted;
  final Color textFaint;
  final Color accent;
  final Color accent2;
  final Color selection;
  final Color cursor;

  static const fallback = ZenThemeColors(
    background: Color(0xFF070A0E),
    canvas: Color(0xFF0B1016),
    surface: Color(0xFF0E151D),
    surface2: Color(0xFF101A23),
    border: Color(0x33FFFFFF),
    borderSoft: Color(0x1AFFFFFF),
    text: Color(0xFFE9EEF7),
    textMuted: Color(0xFFB2BBC8),
    textFaint: Color(0xFF778199),
    accent: Color(0xFF4A86FF),
    accent2: Color(0xFF5EE38E),
    selection: Color(0x664A86FF),
    cursor: Color(0xFF9EC0FF),
  );

  @override
  ZenThemeColors copyWith({
    Color? background,
    Color? canvas,
    Color? surface,
    Color? surface2,
    Color? border,
    Color? borderSoft,
    Color? text,
    Color? textMuted,
    Color? textFaint,
    Color? accent,
    Color? accent2,
    Color? selection,
    Color? cursor,
  }) {
    return ZenThemeColors(
      background: background ?? this.background,
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      surface2: surface2 ?? this.surface2,
      border: border ?? this.border,
      borderSoft: borderSoft ?? this.borderSoft,
      text: text ?? this.text,
      textMuted: textMuted ?? this.textMuted,
      textFaint: textFaint ?? this.textFaint,
      accent: accent ?? this.accent,
      accent2: accent2 ?? this.accent2,
      selection: selection ?? this.selection,
      cursor: cursor ?? this.cursor,
    );
  }

  @override
  ZenThemeColors lerp(ThemeExtension<ZenThemeColors>? other, double t) {
    if (other is! ZenThemeColors) return this;
    return ZenThemeColors(
      background: Color.lerp(background, other.background, t) ?? background,
      canvas: Color.lerp(canvas, other.canvas, t) ?? canvas,
      surface: Color.lerp(surface, other.surface, t) ?? surface,
      surface2: Color.lerp(surface2, other.surface2, t) ?? surface2,
      border: Color.lerp(border, other.border, t) ?? border,
      borderSoft: Color.lerp(borderSoft, other.borderSoft, t) ?? borderSoft,
      text: Color.lerp(text, other.text, t) ?? text,
      textMuted: Color.lerp(textMuted, other.textMuted, t) ?? textMuted,
      textFaint: Color.lerp(textFaint, other.textFaint, t) ?? textFaint,
      accent: Color.lerp(accent, other.accent, t) ?? accent,
      accent2: Color.lerp(accent2, other.accent2, t) ?? accent2,
      selection: Color.lerp(selection, other.selection, t) ?? selection,
      cursor: Color.lerp(cursor, other.cursor, t) ?? cursor,
    );
  }
}

const List<ZenThemeColors> zenThemes = [
  ZenThemeColors(
    background: Color(0xFF070A0E),
    canvas: Color(0xFF0B1016),
    surface: Color(0xFF0E151D),
    surface2: Color(0xFF101A23),
    border: Color(0x33FFFFFF),
    borderSoft: Color(0x1AFFFFFF),
    text: Color(0xFFE9EEF7),
    textMuted: Color(0xFFB2BBC8),
    textFaint: Color(0xFF778199),
    accent: Color(0xFF4A86FF), // deep blue
    accent2: Color(0xFF5EE38E), // soft green
    selection: Color(0x664A86FF),
    cursor: Color(0xFF9EC0FF),
  ),
  ZenThemeColors(
    background: Color(0xFF0A0B0D),
    canvas: Color(0xFF101114),
    surface: Color(0xFF14161A),
    surface2: Color(0xFF191C21),
    border: Color(0x33FFFFFF),
    borderSoft: Color(0x1AFFFFFF),
    text: Color(0xFFE7E9EE),
    textMuted: Color(0xFFB7BBC4),
    textFaint: Color(0xFF7D828E),
    accent: Color(0xFF8B93A1), // slate
    accent2: Color(0xFF74D6A3), // soft green
    selection: Color(0x668B93A1),
    cursor: Color(0xFFB6BCC8),
  ),
  ZenThemeColors(
    background: Color(0xFF0B0807),
    canvas: Color(0xFF13100E),
    surface: Color(0xFF191411),
    surface2: Color(0xFF221B17),
    border: Color(0x33FFFFFF),
    borderSoft: Color(0x1AFFFFFF),
    text: Color(0xFFF3EAE4),
    textMuted: Color(0xFFCDBBB0),
    textFaint: Color(0xFF9A8579),
    accent: Color(0xFFFF8A3D), // ember
    accent2: Color(0xFF6DE3B8), // cool contrast
    selection: Color(0x66FF8A3D),
    cursor: Color(0xFFFFB589),
  ),
];

const List<String> zenThemeNames = [
  'Deep Blue',
  'Slate',
  'Ember',
];

ThemeData buildZenTheme(ZenThemeColors colors) {
  final base = ThemeData(brightness: Brightness.dark, useMaterial3: true);

  final scheme = ColorScheme.fromSeed(
    seedColor: colors.accent,
    brightness: Brightness.dark,
    surface: colors.surface,
  );

  final textTheme = base.textTheme.apply(
    bodyColor: colors.text,
    displayColor: colors.text,
  );

  return base.copyWith(
    colorScheme: scheme.copyWith(
      primary: colors.accent,
      secondary: colors.accent2,
      surface: colors.surface,
    ),
    scaffoldBackgroundColor: colors.background,
    textTheme: textTheme.copyWith(
      titleMedium: textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
      ),
      bodyLarge: textTheme.bodyLarge?.copyWith(
        fontSize: 18,
        height: 1.58,
        letterSpacing: 0.15,
      ),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: colors.cursor,
      selectionColor: colors.selection,
      selectionHandleColor: colors.cursor,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: colors.surface2.withValues(alpha: 0.92),
      contentTextStyle: TextStyle(color: colors.text),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: colors.surface2.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.borderSoft),
      ),
      textStyle: TextStyle(color: colors.text),
    ),
    extensions: [colors],
  );
}
