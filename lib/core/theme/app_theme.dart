import 'package:flutter/material.dart';

const Color archiveAccentColor = Color(0xFF00E5FF);

class AppTheme {
  AppTheme._();

  static ThemeData dark() {
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xFF0A0A0A),
      fontFamily: 'Roboto',
      colorScheme: ColorScheme.fromSeed(
        seedColor: archiveAccentColor,
        brightness: Brightness.dark,
      ),
    );
  }
}
