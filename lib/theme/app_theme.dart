import 'package:flutter/material.dart';

/// OffNav — Araç Bilgileri ekranı referans renkleri
abstract final class AppColors {
  static const Color primary = Color(0xFF5C42E1);
  static const Color scaffold = Color(0xFF121214);
  static const Color card = Color(0xFF2C2C30);
  static const Color cardTitleBg = Color(0xFF3A3A40);
  static const Color chipIdle = Color(0xFF1E1E22);
  static const Color border = Color(0xFF4A4A52);
  static const Color label = Color(0xFFB8B8C0);
  static const Color onDark = Color(0xFFF2F2F5);
}

ThemeData buildOffNavTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: ColorScheme.dark(
      primary: AppColors.primary,
      surface: AppColors.card,
      onSurface: AppColors.onDark,
    ),
    scaffoldBackgroundColor: AppColors.scaffold,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.chipIdle,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
      labelStyle: const TextStyle(color: AppColors.label),
      hintStyle: TextStyle(color: AppColors.label.withValues(alpha: 0.7)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.selected)) return AppColors.primary;
        return Colors.grey;
      }),
      trackColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.selected)) {
          return AppColors.primary.withValues(alpha: 0.45);
        }
        return Colors.grey.shade800;
      }),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.selected)) return AppColors.primary;
        return null;
      }),
      checkColor: WidgetStateProperty.all(Colors.white),
      side: const BorderSide(color: AppColors.border),
    ),
  );
  return base;
}
