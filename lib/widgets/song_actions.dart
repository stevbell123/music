import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../models/song.dart';
import '../player/player_controller.dart';
import 'cover_image.dart';

void _toast(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), duration: const Duration(seconds: 2)));
}

/// Menu aksi untuk satu lagu (tombol ⋮ atau tekan lama).
Future<void> showSongActions(
  BuildContext context,
  PlayerController controller,
  Song song, {
  String? playlistName,
}) {
  return showModalBottomSheet(
    context: context,
    backgroundColor: const Color(0xFF181818),
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
    builder: (sheetContext) {
      final fav = controller.isFavorite(song);
      Widget item(IconData icon, String label, VoidCallback onTap) => ListTile(
            leading: Icon(icon, color: Colors.white70),
            title: Text(label, style: const TextStyle(color: Colors.white)),
            onTap: () {
              Navigator.pop(sheetContext);
              onTap();
            },
          );
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              leading: CoverImage(url: song.artUrl, fallbackTitle: song.title, size: 48),
              title: Text(song.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              subtitle: Text(song.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white54)),
            ),
            const Divider(color: Colors.white12, height: 1),
            item(Icons.playlist_play_rounded, 'Putar berikutnya', () {
              controller.playNext(song);
              _toast(context, 'Diputar setelah lagu ini');
            }),
            item(Icons.queue_music_rounded, 'Tambah ke antrean', () {
              controller.addToQueue(song);
              _toast(context, 'Ditambahkan ke antrean');
            }),
            item(Icons.playlist_add_rounded, 'Tambah ke playlist',
                () => showAddToPlaylist(context, controller, song)),
            item(fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                fav ? 'Hapus dari Disukai' : 'Tambah ke Disukai',
                () => controller.toggleFavorite(song)),
            if (playlistName != null)
              item(Icons.remove_circle_outline_rounded, 'Hapus dari "$playlistName"',
                  () => controller.removeFromPlaylist(playlistName, song)),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
}

/// Pilih playlist tujuan, atau buat playlist baru.
Future<void> showAddToPlaylist(
    BuildContext context, PlayerController controller, Song song) {
  return showModalBottomSheet(
    context: context,
    backgroundColor: const Color(0xFF181818),
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
    builder: (sheetContext) {
      final names = controller.playlistNames;
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.6),
          child: ListView(
            shrinkWrap: true,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Text('Tambah ke playlist',
                    style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
              ),
              ListTile(
                leading: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                      color: Colors.white10, borderRadius: BorderRadius.circular(6)),
                  child: const Icon(Icons.add_rounded, color: archiveAccentColor),
                ),
                title: const Text('Playlist baru', style: TextStyle(color: Colors.white)),
                onTap: () async {
                  Navigator.pop(sheetContext);
                  final name = await askText(context, 'Nama playlist baru', 'Playlist saya');
                  if (name == null) return;
                  final created = await controller.createPlaylist(name, songs: [song]);
                  if (context.mounted) _toast(context, 'Ditambahkan ke "$created"');
                },
              ),
              ...names.map((name) => ListTile(
                    leading: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                          color: Colors.white10, borderRadius: BorderRadius.circular(6)),
                      child: const Icon(Icons.queue_music_rounded, color: Colors.white54),
                    ),
                    title: Text(name, style: const TextStyle(color: Colors.white)),
                    subtitle: Text('${controller.playlist(name).length} lagu',
                        style: const TextStyle(color: Colors.white54, fontSize: 12)),
                    onTap: () async {
                      Navigator.pop(sheetContext);
                      final added = await controller.addToPlaylist(name, song);
                      if (context.mounted) {
                        _toast(context, added ? 'Ditambahkan ke "$name"' : 'Sudah ada di "$name"');
                      }
                    },
                  )),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );
    },
  );
}

/// Dialog input teks sederhana. Null kalau dibatalkan.
Future<String?> askText(BuildContext context, String title, String hint,
    {String initial = ''}) {
  final controller = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: const Color(0xFF282828),
      title: Text(title, style: const TextStyle(color: Colors.white)),
      content: TextField(
        controller: controller,
        autofocus: true,
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
            hintText: hint, hintStyle: const TextStyle(color: Colors.white30)),
        onSubmitted: (v) => Navigator.pop(dialogContext, v.trim().isEmpty ? null : v.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Batal', style: TextStyle(color: Colors.white70)),
        ),
        TextButton(
          onPressed: () {
            final v = controller.text.trim();
            Navigator.pop(dialogContext, v.isEmpty ? null : v);
          },
          child: const Text('Simpan', style: TextStyle(color: archiveAccentColor)),
        ),
      ],
    ),
  );
}
