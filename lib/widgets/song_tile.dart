import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../models/song.dart';
import '../player/player_controller.dart';
import 'cover_image.dart';
import 'song_actions.dart';

/// Baris lagu: cover, judul, artis · durasi, favorit, dan menu ⋮.
class SongTile extends StatelessWidget {
  final Song song;
  final PlayerController controller;
  final VoidCallback onTap;

  /// Kalau diisi, menu ⋮ punya opsi "Hapus dari playlist".
  final String? playlistName;

  /// Pegangan untuk menyeret (mengatur urutan playlist).
  final Widget? dragHandle;

  const SongTile({
    super.key,
    required this.song,
    required this.controller,
    required this.onTap,
    this.playlistName,
    this.dragHandle,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([controller, controller.offline]),
      builder: (context, _) {
        final loading = controller.isLoadingSong(song);
        final playing = controller.currentSong == song;
        final fav = controller.isFavorite(song);
        final saved = controller.offline.isDownloaded(song);
        final progress = controller.offline.progressOf(song);
        final subtitle = [song.artist, song.durationText]
            .where((s) => s.isNotEmpty && s != 'Unknown')
            .join(' · ');

        return ListTile(
          contentPadding: const EdgeInsets.only(left: 16, right: 4),
          leading: SizedBox(
            width: 52,
            height: 52,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CoverImage(url: song.artUrl, fallbackTitle: song.title, size: 52),
                if (loading)
                  Container(
                    decoration: BoxDecoration(
                        color: Colors.black54, borderRadius: BorderRadius.circular(6)),
                    padding: const EdgeInsets.all(14),
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: context.accent),
                  ),
              ],
            ),
          ),
          title: Text(song.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: playing ? context.accent : Colors.white,
                  fontWeight: FontWeight.w500)),
          subtitle: Row(
            children: [
              if (saved)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Icon(Icons.download_done_rounded,
                      size: 15, color: context.accent, semanticLabel: 'Sudah diunduh'),
                )
              else if (progress != null)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(
                        strokeWidth: 2,
                        value: progress,
                        backgroundColor: Colors.white24,
                        color: context.accent),
                  ),
                ),
              Expanded(
                child: Text(subtitle.isEmpty ? 'ArchiveMusic' : subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white54, fontSize: 13)),
              ),
            ],
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: Icon(fav ? Icons.favorite : Icons.favorite_border,
                    size: 22, color: fav ? context.accent : Colors.white38),
                onPressed: () => controller.toggleFavorite(song),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.more_vert_rounded, color: Colors.white54),
                onPressed: () => showSongActions(context, controller, song,
                    playlistName: playlistName),
              ),
              if (dragHandle != null) dragHandle!,
            ],
          ),
          onTap: loading ? null : onTap,
          onLongPress: () =>
              showSongActions(context, controller, song, playlistName: playlistName),
        );
      },
    );
  }
}
