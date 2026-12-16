import 'dart:math';

import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../player/player_controller.dart';
import 'main_shell.dart';

/// Intro saat aplikasi dibuka. Menyambung dari splash bawaan Android
/// (logo yang sama), lalu batang equalizer "hidup" sambil data dimuat.
/// Ringan: satu AnimationController + CustomPainter, tanpa gambar/Lottie.
class AppBootstrap extends StatefulWidget {
  final PlayerController controller;
  const AppBootstrap({super.key, required this.controller});

  @override
  State<AppBootstrap> createState() => _AppBootstrapState();
}

class _AppBootstrapState extends State<AppBootstrap> {
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    // Tampil minimal sebentar supaya animasinya terlihat, tapi tidak
    // lebih lama dari yang dibutuhkan untuk memuat data.
    await Future.wait([
      // Kalau gagal memuat data lokal, aplikasi tetap dibuka.
      widget.controller.init().catchError((_) {}),
      Future<void>.delayed(const Duration(milliseconds: 1300)),
    ]);
    if (mounted) setState(() => _ready = true);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 450),
      switchInCurve: Curves.easeOut,
      child: _ready
          ? MainShell(controller: widget.controller)
          : const _SplashView(key: ValueKey('splash')),
    );
  }
}

class _SplashView extends StatefulWidget {
  const _SplashView({super.key});

  @override
  State<_SplashView> createState() => _SplashViewState();
}

class _SplashViewState extends State<_SplashView> with SingleTickerProviderStateMixin {
  late final AnimationController _anim =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))
        ..repeat();

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RepaintBoundary(
              child: CustomPaint(
                size: const Size(144, 144),
                painter: _BarsPainter(_anim),
              ),
            ),
            const SizedBox(height: 8),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeOut,
              builder: (context, t, child) => Opacity(
                opacity: t,
                child: Transform.translate(offset: Offset(0, 12 * (1 - t)), child: child),
              ),
              child: const Column(
                children: [
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(
                          text: 'Archive',
                          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
                      TextSpan(
                          text: 'Music',
                          style: TextStyle(fontWeight: FontWeight.w300, color: archiveAccentColor)),
                    ]),
                    style: TextStyle(fontSize: 30, letterSpacing: 0.5),
                  ),
                  SizedBox(height: 6),
                  Text('Dengar tanpa jeda.',
                      style: TextStyle(color: Colors.white38, fontSize: 13, letterSpacing: 1.2)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lima batang seperti logo; tingginya bergelombang seperti equalizer.
class _BarsPainter extends CustomPainter {
  _BarsPainter(this.anim) : super(repaint: anim);
  final Animation<double> anim;

  // Posisi & tinggi dasar sama dengan logo vektor (viewport 108).
  static const _xs = [33.0, 43.5, 54.0, 64.5, 75.0];
  static const _half = [9.0, 17.0, 24.0, 14.0, 7.0];

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 108;
    final t = anim.value * 2 * pi;
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 7 * k;

    for (var i = 0; i < 5; i++) {
      final wave = 0.65 + 0.35 * sin(t + i * 1.1);
      final h = _half[i] * wave + 4;
      paint.color = i == 2 ? Colors.white : archiveAccentColor;
      canvas.drawLine(Offset(_xs[i] * k, (52 - h) * k), Offset(_xs[i] * k, (52 + h) * k), paint);
    }
    paint
      ..color = archiveAccentColor.withValues(alpha: 0.5)
      ..strokeWidth = 3 * k;
    canvas.drawLine(Offset(30 * k, 84 * k), Offset(78 * k, 84 * k), paint);
  }

  @override
  bool shouldRepaint(_BarsPainter old) => false;
}
