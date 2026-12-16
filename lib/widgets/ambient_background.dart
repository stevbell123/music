import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';

/// Latar "ikut warna lagu": gradasi dari warna gelap cover lagu ke hitam.
/// Berganti warna dengan halus (±1 detik) setiap lagu berubah.
/// Ringan: hanya satu gradasi, tanpa blur atau gambar.
class AmbientBackground extends StatelessWidget {
  final ValueNotifier<AppColors> colors;
  final Widget child;

  /// Seberapa jauh warna turun ke bawah (0..0.8).
  final double reach;

  const AmbientBackground({
    super.key,
    required this.colors,
    required this.child,
    this.reach = 0.6,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppColors>(
      valueListenable: colors,
      builder: (context, value, _) => TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: value.ambient),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOut,
        builder: (context, color, _) => DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              // Beberapa titik warna supaya gradasinya halus (tanpa garis).
              colors: [
                color ?? value.ambient,
                Color.lerp(color ?? value.ambient, const Color(0xFF0A0A0A), 0.45)!,
                Color.lerp(color ?? value.ambient, const Color(0xFF0A0A0A), 0.8)!,
                const Color(0xFF0A0A0A),
              ],
              stops: [0, reach * 0.45, reach * 0.8, reach * 1.25],
            ),
          ),
          child: child,
        ),
      ),
      child: child,
    );
  }
}
