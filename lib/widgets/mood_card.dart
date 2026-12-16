import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../services/mood.dart';

/// Kartu besar mood yang berubah sesuai jam (pagi, siang, sore, malam,
/// tengah malam). Hanya gradien + teks, tanpa gambar, supaya ringan.
class MoodCard extends StatelessWidget {
  final Mood mood;
  final bool loading;
  final VoidCallback? onPlay;
  const MoodCard({super.key, required this.mood, required this.loading, this.onPlay});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 400),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          colors: mood.colors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('MOOD SEKARANG',
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.75),
                        fontSize: 11,
                        letterSpacing: 1.4,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text('${mood.emoji} ${mood.title}',
                    style: const TextStyle(
                        color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(mood.subtitle,
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 13)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Material(
            color: Colors.white,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onPlay,
              child: SizedBox(
                width: 52,
                height: 52,
                child: loading
                    ? const Padding(
                        padding: EdgeInsets.all(15),
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.black),
                      )
                    : const Icon(Icons.play_arrow_rounded, color: Colors.black, size: 32),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Ajakan membuka Rekap Mingguan.
class RecapTeaser extends StatelessWidget {
  final VoidCallback onTap;
  const RecapTeaser({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: const Padding(
          padding: EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(Icons.auto_graph_rounded, color: archiveAccentColor, size: 30),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Rekap minggu ini',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    Text('Lagu teratas, total menit, dan tipe pendengarmu',
                        style: TextStyle(color: Colors.white54, fontSize: 12)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: Colors.white38),
            ],
          ),
        ),
      ),
    );
  }
}
