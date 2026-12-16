import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../models/song.dart';
import '../player/player_controller.dart';
import '../widgets/ambient_background.dart';
import '../widgets/cover_image.dart';
import '../widgets/song_actions.dart';
import '../widgets/song_tile.dart';

/// Layar daftar lagu untuk "Lagu yang Disukai" dan playlist buatan.
class SongListScreen extends StatefulWidget {
  final PlayerController controller;

  /// Null = Lagu yang Disukai.
  final String? playlistName;
  final ValueChanged<Object> onError;

  const SongListScreen({
    super.key,
    required this.controller,
    required this.onError,
    this.playlistName,
  });

  @override
  State<SongListScreen> createState() => _SongListScreenState();
}

class _SongListScreenState extends State<SongListScreen> {
  late String? _name = widget.playlistName;

  PlayerController get _c => widget.controller;
  bool get _isFavorites => _name == null;

  List<Song> _songs() => _isFavorites ? _c.favorites : _c.playlist(_name!);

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
        foregroundColor: Colors.white,
        actions: [
          if (!_isFavorites)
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
        listenable: _c,
        builder: (context, _) {
          final songs = _songs();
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
    final covers = songs.where((s) => s.artUrl != null).take(4).toList();
    Widget art;
    if (_isFavorites || covers.length < 4) {
      art = Container(
        width: 150,
        height: 150,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: _isFavorites
                ? [context.accent, Colors.blueAccent.shade700]
                : [const Color(0xFF424242), const Color(0xFF212121)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(_isFavorites ? Icons.favorite_rounded : Icons.queue_music_rounded,
            color: Colors.white, size: 56),
      );
    } else {
      // Kolase 4 cover pertama.
      art = ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: 150,
          height: 150,
          child: GridView.count(
            crossAxisCount: 2,
            physics: const NeverScrollableScrollPhysics(),
            children: covers
                .map((s) => CoverImage(url: s.artUrl, fallbackTitle: s.title, size: 75, radius: 0))
                .toList(),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(child: art),
          const SizedBox(height: 16),
          Text(_isFavorites ? 'Lagu yang Disukai' : _name!,
              style: const TextStyle(
                  fontSize: 26, fontWeight: FontWeight.bold, color: Colors.white)),
          const SizedBox(height: 4),
          Row(
            children: [
              Text('${songs.length} lagu',
                  style: const TextStyle(color: Colors.white54, fontSize: 14)),
              const Spacer(),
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
          if (songs.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 40),
              child: Center(
                child: Text(
                    _isFavorites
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
