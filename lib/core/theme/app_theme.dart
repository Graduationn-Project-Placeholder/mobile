import 'package:flutter/material.dart';

/// Application theme configuration with light and dark mode support
class AppTheme {
  /// Light theme colors
  static const Color lightDarkGreen = Color(0xFF0A3323);
  static const Color lightMossGreen = Color(0xFF748B52);
  static const Color lightBeige = Color(0xFFF4F6F2);
  static const Color lightMidnightGreen = Color(0xFF315C5A);
  static const Color lightOutline = Color(0xFFD9E0D8);
  static const Color lightError = Color(0xFFB5473C);

  /// Dark theme colors
  static const Color darkDarkGreen = Color(0xFF1B4D36);
  static const Color darkMossGreen = Color(0xFF8CA663);
  static const Color darkBeige = Color(0xFF2D372D);
  static const Color darkMidnightGreen = Color(0xFF427D7B);
  static const Color darkOutline = Color(0xFF4A554A);
  static const Color darkError = Color(0xFFD16B55);

  /// Returns the light theme configuration
  static ThemeData get lightTheme {
    return _buildTheme(
      lightDarkGreen,
      lightMossGreen,
      lightBeige,
      lightMidnightGreen,
      lightOutline,
      lightError,
      Brightness.light,
    );
  }

  /// Returns the dark theme configuration
  static ThemeData get darkTheme {
    return _buildTheme(
      darkDarkGreen,
      darkMossGreen,
      darkBeige,
      darkMidnightGreen,
      darkOutline,
      darkError,
      Brightness.dark,
    );
  }

  /// Getter for light mode colors (compatible with existing code)
  static Color get darkGreen => lightDarkGreen;
  static Color get mossGreen => lightMossGreen;
  static Color get beige => lightBeige;
  static Color get midnightGreen => lightMidnightGreen;
  static Color get outline => lightOutline;
  static Color get error => lightError;

  /// Builds theme data with the specified colors
  static ThemeData _buildTheme(
    Color primaryColor,
    Color secondaryColor,
    Color surfaceColor,
    Color accentColor,
    Color outlineColor,
    Color errorColor,
    Brightness brightness,
  ) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: primaryColor,
      brightness: brightness,
    ).copyWith(
      primary: primaryColor,
      secondary: accentColor,
      surface: surfaceColor,
      error: errorColor,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: surfaceColor,
      appBarTheme: AppBarTheme(
        backgroundColor: surfaceColor,
        foregroundColor: primaryColor,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: colorScheme.onSurface,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: surfaceColor,
        elevation: 1,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: outlineColor),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surfaceColor,
        indicatorColor: outlineColor.withValues(alpha: 0.4),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            color: selected ? primaryColor : accentColor,
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          );
        }),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryColor,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: outlineColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: primaryColor, width: 2),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: outlineColor),
        ),
        filled: true,
        fillColor: surfaceColor,
        labelStyle: TextStyle(color: accentColor),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
    );
  }
}
