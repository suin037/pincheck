import 'package:flutter/material.dart';

// 흰 배경 60, 코발트 30, 남색 버튼 10
class Brand {
  static const main = Color(0xFF0047AB);
  static const soft = Color(0xFFE6F3F9);
  static const button = Color(0xFF000080);
  static const ink = Color(0xFF1A1F36);
  static const sub = Color(0xFF69708A);
  static const line = Color(0xFFE4E8F0);
  static const fill = Color(0xFFF4F6F9);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: Brand.main).copyWith(
    primary: Brand.main,
    onPrimary: Colors.white,
    primaryContainer: Brand.soft,
    onPrimaryContainer: Brand.main,
    secondary: Brand.button,
    surface: Colors.white,
    onSurface: Brand.ink,
    onSurfaceVariant: Brand.sub,
    outline: Brand.line,
    outlineVariant: Brand.line,
    surfaceTint: Colors.transparent,
  );
  final round = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: 'Pretendard',
    scaffoldBackgroundColor: Colors.white,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: Brand.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(fontFamily: 'Pretendard', fontSize: 18, fontWeight: FontWeight.w700, color: Brand.ink),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Brand.button,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 52),
        shape: round,
        textStyle: const TextStyle(fontFamily: 'Pretendard', fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Brand.main,
        side: const BorderSide(color: Brand.line),
        minimumSize: const Size(0, 48),
        shape: round,
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: Brand.main)),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Brand.fill,
      hintStyle: const TextStyle(color: Color(0xFF9AA0B4)),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Brand.main, width: 1.5),
      ),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Brand.line),
      ),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      indicatorColor: Brand.soft,
    ),
    dividerTheme: const DividerThemeData(color: Brand.line, space: 1),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: Brand.main, linearTrackColor: Brand.soft),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Brand.main : null),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: Brand.ink),
    dialogTheme: const DialogThemeData(backgroundColor: Colors.white, surfaceTintColor: Colors.transparent),
  );
}
