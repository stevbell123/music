import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../player/player_controller.dart';
import '../services/auto_playlists.dart';
import '../services/offline_store.dart';
import '../widgets/cover_image.dart';
import '../widgets/playlist_cover.dart';
import '../widgets/song_actions.dart';
import 'artist_screen.dart';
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
        listenable: Listenable.merge([controller, controller.offline, controller.follows]),
        builder: (context, _) {
          final names = controller.playlistNames;
          final offline = controller.offline;
          final autos = controller.autoPlaylists();
          final artists = controller.follows.artists;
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
              if (autos.isNotEmpty) ...[
                _section('Dibuat untukmu', 'Disusun dari lagu yang sering kamu putar'),
                SizedBox(
                  height: 176,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: autos.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 12),
                    itemBuilder: (context, i) => _AutoCard(
                      playlist: autos[i],
                      onTap: () => _open(
                          context,
                          SongListScreen.auto(
                              controller: controller, onError: onError, auto: autos[i])),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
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
              if (artists.isNotEmpty)
                _tile(
                  leading: SizedBox(
                    width: 56,
                    height: 56,
                    child: CoverImage(
                        url: artists.first.artUrl,
                        fallbackTitle: artists.first.name,
                        size: 56,
                        radius: 28),
                  ),
                  title: 'Artis yang diikuti',
                  subtitle: '${artists.length} artis'
                      '${controller.follows.newCount() > 0 ? ' · ${controller.follows.newCount()} rilisan baru' : ''}',
                  onTap: () => _showArtists(context),
                ),
              _section('Playlist kamu', null),
              // Tombol besar supaya gampang ditemukan.
              _tile(
                leading: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: context.accent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: context.accent.withValues(alpha: 0.6)),
                  ),
                  child: Icon(Icons.add_rounded, color: context.accent, size: 30),
                ),
                title: 'Buat playlist',
                subtitle: names.isEmpty
                    ? 'Kumpulkan lagu favoritmu jadi satu'
                    : 'Atau impor dari Spotify lewat kartu di atas',
                onTap: () => _create(context),
              ),
              ...names.map((name) {
                final songs = controller.playlist(name);
                return _tile(
                  leading: PlaylistCover(songs: songs, size: 56, title: name),
                  title: name,
                  subtitle: 'Playlist · ${songs.length} lagu',
                  onTap: () => _open(context,
                      SongListScreen(controller: controller, playlistName: name, onError: onError)),
                );
              }),
            ],
          );
        },
      ),
    );
  }

  Widget _section(String title, String? subtitle) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: const TextStyle(
                    color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
            if (subtitle != null)
              Text(subtitle, style: const TextStyle(color: Colors.white54, fontSize: 12)),
          ],
        ),
      );

  /// Daftar artis yang diikuti; ketuk untuk membuka halamannya.
  void _showArtists(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: const Color(0xFF181818),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (sheetContext) => ListenableBuilder(
        listenable: controller.follows,
        builder: (context, _) {
          final artists = controller.follows.artists;
          final now = DateTime.now();
          return ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.7),
            child: ListView(
              shrinkWrap: true,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Text('Artis yang diikuti',
                      style: TextStyle(
                          color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                ),
                for (final a in artists)
                  ListTile(
                    leading: CoverImage(url: a.artUrl, fallbackTitle: a.name, size: 44, radius: 22),
                    title: Text(a.name, style: const TextStyle(color: Colors.white)),
                    subtitle: Text(
                        a.latest.isEmpty
                            ? 'Belum ada rilisan yang dimuat'
                            : '${a.latest.where((r) => r.isNew(now)).isNotEmpty ? 'Ada rilisan baru · ' : ''}'
                                'Terbaru: ${a.latest.first.title}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white54, fontSize: 12)),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      openArtist(context, controller, a.name);
                    },
                  ),
                const SizedBox(height: 12),
              ],
            ),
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

/// Kartu playlist otomatis di "Dibuat untukmu".
class _AutoCard extends StatelessWidget {
  final AutoPlaylist playlist;
  final VoidCallback onTap;
  const _AutoCard({required this.playlist, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final (icon, colors) = autoPlaylistStyle(playlist.id);
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 124,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                GradientArt(icon: icon, colors: colors, size: 124, radius: 10),
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: PlaylistCover(
                        songs: playlist.songs, size: 44, title: playlist.title, radius: 6),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(playlist.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
            Text('${playlist.songs.length} lagu',
                style: const TextStyle(color: Colors.white54, fontSize: 12)),
          ],
        ),
      ),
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
