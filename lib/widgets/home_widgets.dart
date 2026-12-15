import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../models/song.dart';
import '../player/player_controller.dart';
import 'cover_image.dart';

/// Judul bagian, mis. "Rekomendasi untukmu".
class SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? action;
  const SectionHeader({super.key, required this.title, this.subtitle, this.action});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 8, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white54, fontSize: 12)),
                  ),
              ],
            ),
          ),
          if (action != null) action!,
        ],
      ),
    );
  }
}

/// Kotak kecil 2 kolom ala Spotify untuk "baru diputar".
class QuickTile extends StatelessWidget {
  final Song song;
  final PlayerController controller;
  final VoidCallback onTap;
  const QuickTile({super.key, required this.song, required this.controller, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final playing = controller.currentSong == song;
    final loading = controller.isLoadingSong(song);
    return Material(
      color: Colors.white.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: loading ? null : onTap,
        child: Row(
          children: [
            CoverImage(url: song.artUrl, fallbackTitle: song.title, size: 52, radius: 0),
            const SizedBox(width: 8),
            Expanded(
              child: Text(song.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: playing ? archiveAccentColor : Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600)),
            ),
            if (loading)
              const Padding(
                padding: EdgeInsets.only(right: 8),
                child: SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: archiveAccentColor)),
              )
            else
              const SizedBox(width: 6),
          ],
        ),
      ),
    );
  }
}

/// Kartu lagu untuk daftar horizontal.
class SongCard extends StatelessWidget {
  final Song song;
  final PlayerController controller;
  final VoidCallback onTap;
  final double size;
  const SongCard({
    super.key,
    required this.song,
    required this.controller,
    required this.onTap,
    this.size = 140,
  });

  @override
  Widget build(BuildContext context) {
    final playing = controller.currentSong == song;
    final loading = controller.isLoadingSong(song);
    return SizedBox(
      width: size,
      child: GestureDetector(
        onTap: loading ? null : onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                CoverImage(url: song.artUrl, fallbackTitle: song.title, size: size, radius: 8),
                if (loading || playing)
                  Positioned(
                    right: 6,
                    bottom: 6,
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: const BoxDecoration(
                          color: archiveAccentColor, shape: BoxShape.circle),
                      padding: const EdgeInsets.all(8),
                      child: loading
                          ? const CircularProgressIndicator(strokeWidth: 2, color: Colors.black)
                          : const Icon(Icons.graphic_eq_rounded, size: 16, color: Colors.black),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(song.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: playing ? archiveAccentColor : Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 13)),
            Text(song.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white54, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

/// Daftar horizontal kartu lagu.
class SongCarousel extends StatelessWidget {
  final List<Song> songs;
  final PlayerController controller;
  final ValueChanged<Song> onPlaySong;
  const SongCarousel({super.key, required this.songs, required this.controller, required this.onPlaySong});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 190,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: songs.length,
        separatorBuilder: (_, __) => const SizedBox(width: 14),
        itemBuilder: (context, i) => SongCard(
          song: songs[i],
          controller: controller,
          onTap: () => onPlaySong(songs[i]),
        ),
      ),
    );
  }
}

/// Placeholder ringan saat rekomendasi dimuat (tanpa animasi berat).
class CarouselSkeleton extends StatelessWidget {
  const CarouselSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 190,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: 4,
        separatorBuilder: (_, __) => const SizedBox(width: 14),
        itemBuilder: (_, __) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(8)),
            ),
            const SizedBox(height: 10),
            Container(width: 110, height: 10, color: Colors.white.withValues(alpha: 0.06)),
            const SizedBox(height: 6),
            Container(width: 70, height: 10, color: Colors.white.withValues(alpha: 0.04)),
          ],
        ),
      ),
    );
  }
}

/// Kategori untuk dijelajahi. Mengetuk kartu = mencari kata kuncinya.
class Genre {
  final String label;
  final String query;
  final Color color;
  final IconData icon;
  const Genre(this.label, this.query, this.color, this.icon);
}

const genres = <Genre>[
  Genre('Pop Indonesia', 'pop indonesia hits', Color(0xFFE91E63), Icons.favorite_rounded),
  Genre('Galau', 'lagu galau indonesia', Color(0xFF5C6BC0), Icons.nights_stay_rounded),
  Genre('K-Pop', 'kpop hits', Color(0xFFAB47BC), Icons.auto_awesome_rounded),
  Genre('Lo-fi & Santai', 'lofi chill', Color(0xFF26A69A), Icons.coffee_rounded),
  Genre('Indie', 'indie indonesia', Color(0xFFFF7043), Icons.album_rounded),
  Genre('Dangdut', 'dangdut koplo terbaru', Color(0xFFFFB300), Icons.celebration_rounded),
  Genre('Rock', 'rock hits', Color(0xFFD32F2F), Icons.bolt_rounded),
  Genre('Hip-Hop', 'hip hop hits', Color(0xFF546E7A), Icons.mic_rounded),
  Genre('Olahraga', 'workout music', Color(0xFF43A047), Icons.fitness_center_rounded),
  Genre('Fokus', 'focus study music', Color(0xFF1E88E5), Icons.menu_book_rounded),
];

/// Grid kartu kategori berwarna (ringan: hanya warna + ikon, tanpa gambar).
class GenreGrid extends StatelessWidget {
  final ValueChanged<String> onSelect;
  final int? limit;
  const GenreGrid({super.key, required this.onSelect, this.limit});

  @override
  Widget build(BuildContext context) {
    final items = limit == null ? genres : genres.take(limit!).toList();
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 2.3,
      ),
      itemCount: items.length,
      itemBuilder: (context, i) {
        final g = items[i];
        return Material(
          color: g.color,
          borderRadius: BorderRadius.circular(8),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onSelect(g.query),
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(g.label,
                      style: const TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                ),
                Positioned(
                  right: -8,
                  bottom: -8,
                  child: Transform.rotate(
                    angle: 0.35,
                    child: Icon(g.icon, size: 54, color: Colors.white.withValues(alpha: 0.35)),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
