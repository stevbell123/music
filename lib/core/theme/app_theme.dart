import 'package:flutter/material.dart';

/// Warna merek (logo, splash). Warna aksen di dalam aplikasi mengikuti
/// cover lagu lewat [AppColors].
const Color archiveAccentColor = Color(0xFF00E5FF);

/// Warna tema "ikut warna lagu": aksen terang untuk tombol/sorotan dan
/// warna latar ambient yang gelap, keduanya diturunkan dari cover.
class AppColors {
  final Color accent;
  final Color ambient;
  const AppColors({required this.accent, required this.ambient});

  static const initial = AppColors(
    accent: archiveAccentColor,
    ambient: Color(0xFF0B2A2E),
  );

  factory AppColors.fromCover({required Color dominant, required Color vivid}) {
    // Aksen: cukup terang & jenuh supaya terbaca di latar gelap.
    var a = HSLColor.fromColor(vivid);
    if (a.saturation < 0.15) {
      // Cover hitam-putih: pakai cyan merek supaya tetap ada warna.
      a = HSLColor.fromColor(archiveAccentColor);
    }
    a = a
        .withSaturation(a.saturation.clamp(0.45, 0.9))
        .withLightness(a.lightness.clamp(0.58, 0.72));

    // Latar: versi sangat gelap dari warna dominan.
    final d = HSLColor.fromColor(dominant);
    final ambient = d
        .withSaturation((d.saturation * 0.8).clamp(0.0, 0.6))
        .withLightness(d.lightness.clamp(0.10, 0.2));

    return AppColors(accent: a.toColor(), ambient: ambient.toColor());
  }

  @override
  bool operator ==(Object other) =>
      other is AppColors && other.accent == accent && other.ambient == ambient;

  @override
  int get hashCode => Object.hash(accent, ambient);
}

class AppTheme {
  AppTheme._();

  static ThemeData dark([AppColors colors = AppColors.initial]) {
    final scheme = ColorScheme.fromSeed(
      seedColor: colors.accent,
      brightness: Brightness.dark,
    ).copyWith(primary: colors.accent, onPrimary: Colors.black);
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xFF0A0A0A),
      fontFamily: 'Roboto',
      colorScheme: scheme,
      progressIndicatorTheme: ProgressIndicatorThemeData(color: colors.accent),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    );
  }
}

/// Akses cepat warna aksen dinamis: `context.accent`.
extension AccentContext on BuildContext {
  Color get accent => Theme.of(this).colorScheme.primary;
}
