import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../models/song.dart';
import '../player/player_controller.dart';
import '../services/auto_playlists.dart';
import '../services/offline_store.dart';
import '../services/youtube_source.dart';
import '../widgets/ambient_background.dart';
import '../widgets/playlist_cover.dart';
import '../widgets/song_actions.dart';
import '../widgets/song_tile.dart';

/// Layar daftar lagu untuk "Lagu yang Disukai", unduhan, playlist buatan,
/// dan playlist otomatis.
class SongListScreen extends StatefulWidget {
  final PlayerController controller;

  /// Null = Lagu yang Disukai (atau unduhan kalau [isDownloads]).
  final String? playlistName;
  final bool isDownloads;

  /// Playlist otomatis (hanya dibaca, bisa disimpan jadi playlist).
  final AutoPlaylist? auto;
  final ValueChanged<Object> onError;

  const SongListScreen({
    super.key,
    required this.controller,
    required this.onError,
    this.playlistName,
  })  : isDownloads = false,
        auto = null;

  const SongListScreen.downloads({super.key, required this.controller, required this.onError})
      : playlistName = null,
        isDownloads = true,
        auto = null;

  const SongListScreen.auto(
      {super.key, required this.controller, required this.onError, required AutoPlaylist this.auto})
      : playlistName = null,
        isDownloads = false;

  @override
  State<SongListScreen> createState() => _SongListScreenState();
}

class _SongListScreenState extends State<SongListScreen> {
  late String? _name = widget.playlistName;

  PlayerController get _c => widget.controller;
  bool get _isDownloads => widget.isDownloads;
  AutoPlaylist? get _auto => widget.auto;
  bool get _isFavorites => _name == null && !_isDownloads && _auto == null;
  String get _title =>
      _auto?.title ?? (_isDownloads ? 'Unduhan' : _name ?? 'Lagu yang Disukai');

  List<Song> _songs() => _auto != null
      ? _auto!.songs
      : _isDownloads
          ? _c.offline.downloads
          : _isFavorites
              ? _c.favorites
              : _c.playlist(_name!);

  Future<void> _saveAuto(List<Song> songs) async {
    final messenger = ScaffoldMessenger.of(context);
    final name = await _c.createPlaylist(_auto!.title, songs: songs);
    messenger.showSnackBar(SnackBar(
        content: Text('Disimpan sebagai playlist "$name"'),
        duration: const Duration(seconds: 2)));
  }

  /// Unduh semua lagu. Perkiraan ukuran ditampilkan kalau pakai data seluler.
  Future<void> _downloadAll(List<Song> songs) async {
    final offline = _c.offline;
    final missing =
        songs.where((s) => !offline.isDownloaded(s) && !offline.isPending(s)).toList();
    final messenger = ScaffoldMessenger.of(context);
    if (missing.isEmpty) {
      messenger.showSnackBar(const SnackBar(
          content: Text('Semua lagu sudah diunduh'), duration: Duration(seconds: 2)));
      return;
    }
    if (await _c.source.isMetered()) {
      final kbps = switch (await _c.effectiveQuality()) {
        AudioQuality.high => 132,
        AudioQuality.saver => 50,
        _ => 70,
      };
      final seconds = missing.fold<int>(0, (sum, s) => sum + (s.durationSec ?? 240));
      if (!mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: const Color(0xFF282828),
          title: const Text('Unduh pakai data seluler?', style: TextStyle(color: Colors.white)),
          content: Text(
              '${missing.length} lagu, perkiraan ${formatBytes(seconds * kbps * 1000 ~/ 8)}.',
              style: const TextStyle(color: Colors.white70)),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Batal', style: TextStyle(color: Colors.white70))),
            TextButton(
                onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Unduh')),
          ],
        ),
      );
      if (ok != true) return;
    }
    final added = offline.download(missing);
    messenger.showSnackBar(SnackBar(
        content: Text('Mengunduh $added lagu'), duration: const Duration(seconds: 2)));
  }

  /// Antrean unduhan & yang gagal.
  Widget _downloadStatus() {
    final offline = _c.offline;
    Widget row(String text, String action, VoidCallback onTap) => Row(
          children: [
            Expanded(child: Text(text, style: const TextStyle(color: Colors.white70))),
            TextButton(onPressed: onTap, child: Text(action)),
          ],
        );
    return Column(
      children: [
        if (offline.isWaiting)
          row('${offline.pendingCount} lagu menunggu Wi-Fi', 'Unduh sekarang', offline.resume)
        else if (offline.pendingCount > 0)
          row('Mengunduh, ${offline.pendingCount} lagu lagi', 'Batalkan', offline.cancelAll),
        if (offline.failedCount > 0)
          row('${offline.failedCount} lagu gagal diunduh', 'Coba lagi', offline.retryFailed),
      ],
    );
  }

  Future<void> _play(List<Song> songs, {int start = 0, bool shuffle = false}) async {
    try {
      await _c.playList(songs, start: start, shuffle: shuffle);
    } catch (e) {
      widget.onError(e);
    }
  }

  Future<void> _rename() async {
    final newName = await askText(context, 'Ganti nama playlist', 'Nama', initial: _name!);
    if (newName == null) return;
    final result = await _c.renamePlaylist(_name!, newName);
    if (mounted) setState(() => _name = result);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF282828),
        title: Text('Hapus "$_name"?', style: const TextStyle(color: Colors.white)),
        content: const Text('Lagu-lagunya tidak ikut terhapus dari favorit.',
            style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal', style: TextStyle(color: Colors.white70))),
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Hapus', style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    );
    if (ok == true) {
      await _c.deletePlaylist(_name!);
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AmbientBackground(
      colors: widget.controller.themeColors,
      child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: Colors.white,
        actions: [
          if (_name != null)
            PopupMenuButton<String>(
              color: const Color(0xFF282828),
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (v) => v == 'rename' ? _rename() : _delete(),
              itemBuilder: (_) => const [
                PopupMenuItem(
                    value: 'rename',
                    child: Text('Ganti nama', style: TextStyle(color: Colors.white))),
                PopupMenuItem(
                    value: 'delete',
                    child: Text('Hapus playlist', style: TextStyle(color: Colors.redAccent))),
              ],
            ),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([_c, _c.offline]),
        builder: (context, _) {
          final songs = _songs();
          if (_name != null && songs.length > 1) {
            // Playlist buatan: urutan bisa diubah dengan menyeret ≡.
            return ReorderableListView.builder(
              padding: const EdgeInsets.only(bottom: 32),
              header: _header(songs),
              buildDefaultDragHandles: false,
              itemCount: songs.length,
              onReorder: (from, to) =>
                  _c.movePlaylistSong(_name!, from, to > from ? to - 1 : to),
              itemBuilder: (context, i) => SongTile(
                // Indeks ikut jadi kunci: playlist impor bisa berisi lagu kembar.
                key: ValueKey('${songs[i].key}#$i'),
                song: songs[i],
                controller: _c,
                playlistName: _name,
                // Seret langsung, atau tahan dulu lalu seret (tanpa membuka
                // menu lagu yang muncul saat baris ditekan lama).
                dragHandle: ReorderableDelayedDragStartListener(
                  index: i,
                  child: ReorderableDragStartListener(
                    index: i,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                      child: Icon(Icons.drag_handle_rounded, color: Colors.white38),
                    ),
                  ),
                ),
                onTap: () => _play(songs, start: i),
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.only(bottom: 32),
            itemCount: songs.length + 1,
            itemBuilder: (context, i) {
              if (i == 0) return _header(songs);
              final song = songs[i - 1];
              return SongTile(
                song: song,
                controller: _c,
                playlistName: _name,
                onTap: () => _play(songs, start: i - 1),
              );
            },
          );
        },
      ),
      ),
    );
  }

  Widget _header(List<Song> songs) {
    Widget art;
    if (_auto != null) {
      final (icon, colors) = autoPlaylistStyle(_auto!.id);
      art = GradientArt(icon: icon, colors: colors, size: 150, radius: 8);
    } else if (_name != null) {
      art = PlaylistCover(songs: songs, size: 150, title: _name!, radius: 8);
    } else {
      art = Container(
        width: 150,
        height: 150,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: _isDownloads
                ? const [Color(0xFF2E7D32), Color(0xFF0B3D12)]
                : _isFavorites
                    ? [context.accent, Colors.blueAccent.shade700]
                    : const [Color(0xFF424242), Color(0xFF212121)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
            _isDownloads
                ? Icons.download_done_rounded
                : _isFavorites
                    ? Icons.favorite_rounded
                    : Icons.queue_music_rounded,
            color: Colors.white, size: 56),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(child: art),
          const SizedBox(height: 16),
          GestureDetector(
            onTap: _name == null ? null : _rename,
            child: Row(
              children: [
                Flexible(
                  child: Text(_title,
                      style: const TextStyle(
                          fontSize: 26, fontWeight: FontWeight.bold, color: Colors.white)),
                ),
                if (_name != null)
                  const Padding(
                    padding: EdgeInsets.only(left: 8),
                    child: Icon(Icons.edit_rounded, color: Colors.white38, size: 20),
                  ),
              ],
            ),
          ),
          if (_auto != null)
            Text(_auto!.subtitle, style: const TextStyle(color: Colors.white70, fontSize: 13)),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                    _isDownloads
                        ? '${songs.length} lagu · ${formatBytes(_c.offline.downloadBytes)}'
                            '${_c.offline.smartCount > 0 ? '\n${_c.offline.smartCount} dari Unduh pintar' : ''}'
                        : _name != null && songs.length > 1
                            ? '${songs.length} lagu · seret ≡ untuk mengatur urutan'
                            : '${songs.length} lagu',
                    style: const TextStyle(color: Colors.white54, fontSize: 14)),
              ),
              if (_auto != null)
                IconButton(
                  tooltip: 'Simpan sebagai playlist',
                  icon: const Icon(Icons.playlist_add_rounded, color: Colors.white70, size: 28),
                  onPressed: songs.isEmpty ? null : () => _saveAuto(songs),
                ),
              if (_c.offline.available && !_isDownloads)
                IconButton(
                  tooltip: 'Unduh semua',
                  icon: const Icon(Icons.download_rounded, color: Colors.white70, size: 28),
                  onPressed: songs.isEmpty ? null : () => _downloadAll(songs),
                ),
              IconButton(
                tooltip: 'Putar acak',
                icon: Icon(Icons.shuffle_rounded, color: context.accent, size: 28),
                onPressed: songs.isEmpty ? null : () => _play(songs, shuffle: true),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: songs.isEmpty ? null : () => _play(songs),
                child: Container(
                  height: 52,
                  width: 52,
                  decoration: BoxDecoration(
                      shape: BoxShape.circle, color: context.accent),
                  child: const Icon(Icons.play_arrow_rounded, color: Colors.black, size: 34),
                ),
              ),
            ],
          ),
          if (_isDownloads) _downloadStatus(),
          if (songs.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 40),
              child: Center(
                child: Text(
                    _isDownloads
                        ? 'Belum ada unduhan.\nKetuk ⋮ pada lagu lalu "Unduh untuk offline".'
                        : _isFavorites
                        ? 'Ketuk ❤️ pada lagu untuk menyimpannya di sini.'
                        : 'Playlist masih kosong.\nTambahkan lagu lewat menu ⋮ di hasil pencarian.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white54)),
              ),
            ),
        ],
      ),
    );
  }
}
