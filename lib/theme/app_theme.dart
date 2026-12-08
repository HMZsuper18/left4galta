import 'package:flutter/material.dart';
import 'app_colors.dart';

class AppTheme {
  static const radiusSm = 10.0;
  static const radiusMd = 14.0;
  static const radiusLg = 20.0;
  static const radiusPill = 999.0;
  static const borderWidth = 1.0;
  static const borderWidthSelected = 2.0;

  static ThemeData get dark {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.orange,
      brightness: Brightness.dark,
      primary: AppColors.orange,
      secondary: AppColors.blue,
      surface: AppColors.surface,
      onSurface: AppColors.cream,
      error: AppColors.red,
    );
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: 'Cairo',
      splashFactory: InkSparkle.splashFactory,
      scaffoldBackgroundColor: Colors.transparent,
    );
    final text = base.textTheme.copyWith(
      displayLarge: const TextStyle(
        fontFamily: 'Cairo',
        fontWeight: FontWeight.w900,
        fontSize: 40,
        height: 1.25,
        color: AppColors.cream,
      ),
      displayMedium: const TextStyle(
        fontFamily: 'Cairo',
        fontWeight: FontWeight.w900,
        fontSize: 34,
        height: 1.25,
        color: AppColors.cream,
      ),
      headlineLarge: const TextStyle(
        fontFamily: 'Cairo',
        fontWeight: FontWeight.w900,
        fontSize: 28,
        height: 1.3,
        color: AppColors.cream,
      ),
      headlineMedium: const TextStyle(
        fontFamily: 'Cairo',
        fontWeight: FontWeight.w900,
        fontSize: 22,
        height: 1.35,
        color: AppColors.cream,
      ),
      titleLarge: const TextStyle(
        fontFamily: 'Cairo',
        fontWeight: FontWeight.w800,
        fontSize: 18,
        height: 1.35,
        color: AppColors.cream,
      ),
      titleMedium: const TextStyle(
        fontFamily: 'Cairo',
        fontWeight: FontWeight.w700,
        fontSize: 16,
        height: 1.45,
        color: AppColors.cream,
      ),
      bodyLarge: const TextStyle(
        fontFamily: 'Cairo',
        fontWeight: FontWeight.w600,
        fontSize: 16,
        height: 1.6,
        color: AppColors.cream,
      ),
      bodyMedium: const TextStyle(
        fontFamily: 'Cairo',
        fontWeight: FontWeight.w600,
        fontSize: 14,
        height: 1.55,
        color: AppColors.cream,
      ),
      labelLarge: const TextStyle(
        fontFamily: 'Cairo',
        fontWeight: FontWeight.w800,
        fontSize: 18,
        height: 1.2,
      ),
    );
    return base.copyWith(
      textTheme: text,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.tealDark,
        hintStyle: const TextStyle(color: AppColors.muted, fontFamily: 'Cairo'),
        labelStyle: const TextStyle(color: AppColors.muted, fontFamily: 'Cairo'),
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: const BorderSide(color: AppColors.border, width: borderWidth),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: const BorderSide(color: AppColors.border, width: borderWidth),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: const BorderSide(color: AppColors.yellow, width: borderWidth),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusLg),
          side: const BorderSide(color: AppColors.border, width: borderWidth),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.surface,
        contentTextStyle: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w600, color: AppColors.cream),
        actionTextColor: AppColors.yellow,
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          side: const BorderSide(color: AppColors.border, width: 2),
        ),
      ),
    );
  }
}
