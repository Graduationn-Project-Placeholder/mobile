import 'package:flutter/material.dart';

/// EcoWatt colour palette — navy, teal, white, restrained green accents.
class AppColors {
  AppColors._();

  // Primary brand
  static const Color navy = Color(0xFF0A2540);
  static const Color navyLight = Color(0xFF1A3A5C);
  static const Color teal = Color(0xFF0D9488);
  static const Color tealDark = Color(0xFF0F766E);
  static const Color tealLight = Color(0xFF14B8A6);

  // Accents
  static const Color green = Color(0xFF16A34A);
  static const Color greenLight = Color(0xFF22C55E);
  static const Color amber = Color(0xFFF59E0B);
  static const Color red = Color(0xFFDC2626);
  static const Color orange = Color(0xFFEA580C);

  // Neutrals — light theme
  static const Color backgroundLight = Color(0xFFF8FAFC);
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color surfaceVariantLight = Color(0xFFF1F5F9);
  static const Color borderLight = Color(0xFFE2E8F0);
  static const Color textPrimaryLight = Color(0xFF0F172A);
  static const Color textSecondaryLight = Color(0xFF64748B);
  static const Color textMutedLight = Color(0xFF94A3B8);

  // Neutrals — dark theme
  static const Color backgroundDark = Color(0xFF0B1220);
  static const Color surfaceDark = Color(0xFF111827);
  static const Color surfaceVariantDark = Color(0xFF1E293B);
  static const Color borderDark = Color(0xFF334155);
  static const Color textPrimaryDark = Color(0xFFF1F5F9);
  static const Color textSecondaryDark = Color(0xFF94A3B8);
  static const Color textMutedDark = Color(0xFF64748B);

  // Semantic
  static const Color success = green;
  static const Color warning = amber;
  static const Color error = red;
  static const Color info = teal;

  // Chart series
  static const List<Color> chartPalette = [
    teal,
    navy,
    green,
    amber,
    Color(0xFF6366F1),
    Color(0xFFEC4899),
  ];
}
