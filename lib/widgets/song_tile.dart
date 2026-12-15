import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../models/song.dart';
import '../player/player_controller.dart';
import '../services/metadata_service.dart';

/// Baris lagu: cover, judul, artis · durasi, tombol favorit.
class SongTile extends StatelessWidget {
  final Song song;
  final PlayerController controller;
  final VoidCallback onTap;
  final Widget? trailing;

  const SongTile({
    super.key,
    required this.song,
    required this.controller,
    required this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final loading = controller.isLoadingSong(song);
        final playing = controller.currentSong == song;
        final fav = controller.isFavorite(song);
        final subtitle = [song.artist, song.durationText]
            .where((s) => s.isNotEmpty && s != 'Unknown')
            .join(' · ');

        return ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          leading: SizedBox(
            width: 52,
            height: 52,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Image.network(
                    song.artUrl ?? placeholderArt(song.title),
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(color: Colors.white10),
                  ),
                ),
                if (loading)
                  Container(
                    decoration: BoxDecoration(
                        color: Colors.black54, borderRadius: BorderRadius.circular(6)),
                    padding: const EdgeInsets.all(14),
                    child: const CircularProgressIndicator(
                        strokeWidth: 2, color: archiveAccentColor),
                  ),
              ],
            ),
          ),
          title: Text(song.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: playing ? archiveAccentColor : Colors.white,
                  fontWeight: FontWeight.w500)),
          subtitle: Text(subtitle.isEmpty ? 'ArchiveMusic' : subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white54, fontSize: 13)),
          trailing: trailing ??
              IconButton(
                icon: Icon(fav ? Icons.favorite : Icons.favorite_border,
                    color: fav ? archiveAccentColor : Colors.white38),
                onPressed: () => controller.toggleFavorite(song),
              ),
          onTap: loading ? null : onTap,
        );
      },
    );
  }
}
