import 'package:flutter/material.dart';

import '../models/song.dart';
import 'cover_image.dart';

/// Cover playlist otomatis: kolase 4 cover lagu pertama, satu cover kalau
/// lagunya kurang dari 4, atau ikon kalau playlist masih kosong.
class PlaylistCover extends StatelessWidget {
  final List<Song> songs;
  final double size;
  final double radius;
  final String title;
  const PlaylistCover({
    super.key,
    required this.songs,
    required this.size,
    required this.title,
    this.radius = 6,
  });

  @override
  Widget build(BuildContext context) {
    // Satu cover per album saja, supaya kolase tidak berisi gambar kembar.
    final seen = <String>{};
    final covers = [
      for (final s in songs)
        if (s.artUrl != null && seen.add(s.artUrl!)) s,
    ];
    if (covers.isEmpty) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
            color: const Color(0xFF282828), borderRadius: BorderRadius.circular(radius)),
        child: Icon(Icons.queue_music_rounded, color: Colors.white54, size: size * 0.45),
      );
    }
    if (covers.length < 4) {
      return CoverImage(
          url: covers.first.artUrl, fallbackTitle: title, size: size, radius: radius);
    }
    final half = size / 2;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: size,
        height: size,
        child: Wrap(
          children: [
            for (final s in covers.take(4))
              CoverImage(url: s.artUrl, fallbackTitle: s.title, size: half, radius: 0),
          ],
        ),
      ),
    );
  }
}

/// Ikon dan warna untuk playlist otomatis (lihat AutoPlaylist.id).
(IconData, List<Color>) autoPlaylistStyle(String id) => switch (id) {
      'time' => (Icons.wb_twilight_rounded, const [Color(0xFFFF8F00), Color(0xFF6A1B9A)]),
      'new' => (Icons.fiber_new_rounded, const [Color(0xFF00BFA5), Color(0xFF1A237E)]),
      'top' => (Icons.trending_up_rounded, const [Color(0xFFD81B60), Color(0xFF311B92)]),
      _ => (Icons.history_rounded, const [Color(0xFF8D6E63), Color(0xFF263238)]),
    };

/// Kotak bergradasi dengan ikon, untuk playlist yang tidak punya cover.
class GradientArt extends StatelessWidget {
  final IconData icon;
  final List<Color> colors;
  final double size;
  final double radius;
  const GradientArt(
      {super.key, required this.icon, required this.colors, required this.size, this.radius = 6});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: LinearGradient(
              colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(radius),
        ),
        child: Icon(icon, color: Colors.white, size: size * 0.4),
      );
}
