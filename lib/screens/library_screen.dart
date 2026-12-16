import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../player/player_controller.dart';
import '../services/offline_store.dart';
import '../widgets/cover_image.dart';
import '../widgets/song_actions.dart';
import 'import_screen.dart';
import 'quiz_screen.dart';
import 'recap_screen.dart';
import 'song_list_screen.dart';

/// Koleksi: Lagu yang Disukai, playlist, impor Spotify, rekap mingguan.
class LibraryScreen extends StatelessWidget {
  final PlayerController controller;
  final ValueChanged<Object> onError;
  const LibraryScreen({super.key, required this.controller, required this.onError});

  void _open(BuildContext context, Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  Future<void> _create(BuildContext context) async {
    final name = await askText(context, 'Nama playlist', 'Playlist saya');
    if (name == null) return;
    final created = await controller.createPlaylist(name);
    if (context.mounted) {
      _open(context, SongListScreen(controller: controller, playlistName: created, onError: onError));
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListenableBuilder(
        listenable: Listenable.merge([controller, controller.offline]),
        builder: (context, _) {
          final names = controller.playlistNames;
          final offline = controller.offline;
          return ListView(
            padding: const EdgeInsets.only(bottom: 100),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text('Koleksi Kamu',
                          style: TextStyle(
                              fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white)),
                    ),
                    IconButton(
                      tooltip: 'Buat playlist',
                      icon: const Icon(Icons.add_rounded, color: Colors.white, size: 28),
                      onPressed: () => _create(context),
                    ),
                  ],
                ),
              ),
              // Kartu fitur khas ArchiveMusic
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: _FeatureCard(
                        icon: Icons.auto_graph_rounded,
                        title: 'Rekap',
                        subtitle: 'Minggu & tahun',
                        colors: const [Color(0xFF00838F), Color(0xFF4A148C)],
                        onTap: () => _open(context, RecapScreen(controller: controller)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _FeatureCard(
                        icon: Icons.extension_rounded,
                        title: 'Tebak Lagu',
                        subtitle: 'Main yuk',
                        colors: const [Color(0xFFE65100), Color(0xFF880E4F)],
                        onTap: () => _open(context, QuizScreen(controller: controller)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _FeatureCard(
                        icon: Icons.swap_horiz_rounded,
                        title: 'Spotify',
                        subtitle: 'Impor playlist',
                        colors: const [Color(0xFF1DB954), Color(0xFF0D5C2B)],
                        onTap: () => _open(context, ImportScreen(controller: controller)),
                      ),
                    ),
                  ],
                ),
              ),
              _tile(
                leading: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                        colors: [context.accent, Colors.blueAccent.shade700]),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Icon(Icons.favorite_rounded, color: Colors.white),
                ),
                title: 'Lagu yang Disukai',
                subtitle: 'Playlist · ${controller.favorites.length} lagu',
                onTap: () =>
                    _open(context, SongListScreen(controller: controller, onError: onError)),
              ),
              if (offline.available)
                _tile(
                  leading: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                        color: const Color(0xFF1B5E20), borderRadius: BorderRadius.circular(6)),
                    child: const Icon(Icons.download_done_rounded, color: Colors.white),
                  ),
                  title: 'Unduhan',
                  subtitle: offline.pendingCount > 0
                      ? '${offline.downloadCount} lagu · ${offline.pendingCount} '
                          '${offline.isWaiting ? 'menunggu' : 'sedang diunduh'}'
                      : '${offline.downloadCount} lagu · ${formatBytes(offline.downloadBytes)}',
                  onTap: () => _open(context,
                      SongListScreen.downloads(controller: controller, onError: onError)),
                ),
              ...names.map((name) {
                final songs = controller.playlist(name);
                final cover = songs.where((s) => s.artUrl != null).firstOrNull;
                return _tile(
                  leading: cover == null
                      ? Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                              color: const Color(0xFF282828),
                              borderRadius: BorderRadius.circular(6)),
                          child: const Icon(Icons.queue_music_rounded, color: Colors.white54),
                        )
                      : CoverImage(url: cover.artUrl, fallbackTitle: name, size: 56),
                  title: name,
                  subtitle: 'Playlist · ${songs.length} lagu',
                  onTap: () => _open(context,
                      SongListScreen(controller: controller, playlistName: name, onError: onError)),
                );
              }),
              if (names.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                      'Belum ada playlist. Ketuk + untuk membuat, atau impor dari Spotify.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white38)),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _tile({
    required Widget leading,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: leading,
      title: Text(title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500)),
      subtitle: Text(subtitle, style: const TextStyle(color: Colors.white54, fontSize: 13)),
      onTap: onTap,
    );
  }
}

class _FeatureCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final List<Color> colors;
  final VoidCallback onTap;
  const _FeatureCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(gradient: LinearGradient(colors: colors)),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: Colors.white, size: 26),
                const SizedBox(height: 14),
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                Text(subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 12)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
