import 'package:flutter/material.dart';

class AppTheme {
  // 「日常」のデフォルトに近いサーモンピンク
  static const Color primary = Color(0xFFFF8A95);
  static const Color primaryDark = Color(0xFFF06A78);
  static const Color accent = Color(0xFFFF6577);
  static const Color saturday = Color(0xFF29B6F6);
  static const Color sunday = Color(0xFFFF5252);
  static const Color tagColor = Color(0xFF1E88E5);

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: primary,
      primary: primary,
      secondary: accent,
      brightness: Brightness.light,
      surface: Colors.white,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: Colors.white,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: Color(0xFF333333),
        elevation: 0,
        scrolledUnderElevation: 0.5,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: TextStyle(color: Color(0xFF333333), fontSize: 18, fontWeight: FontWeight.w600),
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: primaryDark,
        unselectedLabelColor: Color(0xFF8A8A8A),
        indicatorColor: primaryDark,
        indicatorSize: TabBarIndicatorSize.tab,
        labelStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        dividerColor: Color(0xFFEDEDED),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: accent,
        foregroundColor: Colors.white,
        shape: CircleBorder(),
      ),
      dividerTheme: const DividerThemeData(color: Color(0xFFF0F0F0), thickness: 1, space: 1),
      cardTheme: const CardThemeData(color: Colors.white, elevation: 0, margin: EdgeInsets.zero),
      inputDecorationTheme: const InputDecorationTheme(border: InputBorder.none),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
      textTheme: const TextTheme(
        bodyMedium: TextStyle(fontSize: 15, height: 1.6, color: Color(0xFF333333)),
        bodyLarge: TextStyle(fontSize: 16, height: 1.7, color: Color(0xFF333333)),
      ),
    );
  }
}
