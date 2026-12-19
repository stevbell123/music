import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../models/song.dart';
import '../player/player_controller.dart';
import '../services/youtube_source.dart';
import '../widgets/ambient_background.dart';
import '../widgets/cover_image.dart';
import '../widgets/home_widgets.dart';
import '../widgets/song_actions.dart';
import '../widgets/song_tile.dart';

void openArtist(BuildContext context, PlayerController c, String name) => Navigator.push(
    context, MaterialPageRoute(builder: (_) => ArtistScreen(controller: c, name: name)));

void openAlbum(BuildContext context, PlayerController c, Album album) => Navigator.push(
    context, MaterialPageRoute(builder: (_) => AlbumScreen(controller: c, album: album)));

/// Halaman artis: foto, lagu populer, dan album.
class ArtistScreen extends StatefulWidget {
  final PlayerController controller;
  final String name;
  const ArtistScreen({super.key, required this.controller, required this.name});

  @override
  State<ArtistScreen> createState() => _ArtistScreenState();
}

class _ArtistScreenState extends State<ArtistScreen> {
  late Future<(Artist, List<Song>, List<Album>)> _future = _load();

  PlayerController get _c => widget.controller;

  bool _matches(String artist) =>
      artist.toLowerCase().contains(widget.name.trim().toLowerCase());

  Future<(Artist, List<Song>, List<Album>)> _load() async {
    // Foto dan album hanya pelengkap: kalau gagal, lagunya tetap tampil.
    final artists =
        _c.source.searchArtists(widget.name).catchError((_) => const <Artist>[]);
    final albums = _c.source.searchAlbums(widget.name).catchError((_) => const <Album>[]);
    final songs = await _c.source.search(widget.name);
    final own = songs.where((s) => _matches(s.artist)).toList();
    final artist = (await artists).where((a) => _matches(a.name)).firstOrNull;
    return (
      artist ?? Artist(widget.name, own.firstOrNull?.artUrl),
      own.isEmpty ? songs : own,
      (await albums).where((a) => _matches(a.artist)).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _MusicPage(
      controller: _c,
      child: FutureBuilder(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _LoadError(
                error: snapshot.error!, onRetry: () => setState(() => _future = _load()));
          }
          final data = snapshot.data;
          if (data == null) return const Center(child: CircularProgressIndicator());
          final (artist, songs, albums) = data;
          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              Center(
                child: CoverImage(
                    url: artist.artUrl, fallbackTitle: artist.name, size: 150, radius: 75),
              ),
              const SizedBox(height: 12),
              Center(child: _FollowButton(controller: _c, artist: artist)),
              const SizedBox(height: 8),
              _PlayHeader(controller: _c, title: artist.name, subtitle: 'Artis', songs: songs),
              for (final (i, song) in songs.take(10).indexed)
                SongTile(
                  song: song,
                  controller: _c,
                  onTap: () => guarded(context, () => _c.playList(songs, start: i)),
                ),
              if (albums.isNotEmpty) ...[
                const SectionHeader(title: 'Album & single'),
                SizedBox(
                  height: 190,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: albums.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 14),
                    itemBuilder: (context, i) => GestureDetector(
                      onTap: () => openAlbum(context, _c, albums[i]),
                      child: SizedBox(
                        width: 140,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CoverImage(
                                url: albums[i].artUrl,
                                fallbackTitle: albums[i].title,
                                size: 140,
                                radius: 8),
                            const SizedBox(height: 8),
                            Text(albums[i].title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class AlbumScreen extends StatefulWidget {
  final PlayerController controller;
  final Album album;
  const AlbumScreen({super.key, required this.controller, required this.album});

  @override
  State<AlbumScreen> createState() => _AlbumScreenState();
}

class _AlbumScreenState extends State<AlbumScreen> {
  late Future<List<Song>> _future = _load();

  PlayerController get _c => widget.controller;
  Future<List<Song>> _load() => _c.source.albumSongs(widget.album);

  Future<void> _save(List<Song> songs) async {
    final messenger = ScaffoldMessenger.of(context);
    final name = await _c.createPlaylist(widget.album.title, songs: songs);
    messenger.showSnackBar(SnackBar(
        content: Text('Disimpan sebagai playlist "$name"'),
        duration: const Duration(seconds: 2)));
  }

  @override
  Widget build(BuildContext context) {
    final album = widget.album;
    return _MusicPage(
      controller: _c,
      child: FutureBuilder(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _LoadError(
                error: snapshot.error!, onRetry: () => setState(() => _future = _load()));
          }
          final songs = snapshot.data;
          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              Center(
                child: CoverImage(url: album.artUrl, fallbackTitle: album.title, size: 180),
              ),
              const SizedBox(height: 16),
              _PlayHeader(
                controller: _c,
                title: album.title,
                subtitle: songs == null
                    ? 'Album · ${album.artist}'
                    : 'Album · ${album.artist} · ${songs.length} lagu',
                songs: songs ?? const [],
                onSave: songs == null || songs.isEmpty ? null : () => _save(songs),
              ),
              if (songs == null)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                )
              else
                for (final (i, song) in songs.indexed)
                  SongTile(
                    song: song,
                    controller: _c,
                    onTap: () => guarded(context, () => _c.playList(songs, start: i)),
                  ),
            ],
          );
        },
      ),
    );
  }
}

class _MusicPage extends StatelessWidget {
  final PlayerController controller;
  final Widget child;
  const _MusicPage({required this.controller, required this.child});

  @override
  Widget build(BuildContext context) => AmbientBackground(
        colors: controller.themeColors,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
              backgroundColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              foregroundColor: Colors.white),
          body: child,
        ),
      );
}

/// Judul + tombol simpan, acak, dan putar.
class _PlayHeader extends StatelessWidget {
  final PlayerController controller;
  final String title;
  final String subtitle;
  final List<Song> songs;
  final VoidCallback? onSave;
  const _PlayHeader({
    required this.controller,
    required this.title,
    required this.subtitle,
    required this.songs,
    this.onSave,
  });

  @override
  Widget build(BuildContext context) {
    void play({bool shuffle = false}) =>
        guarded(context, () => controller.playList(songs, shuffle: shuffle));
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white)),
                Text(subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white54)),
              ],
            ),
          ),
          if (onSave != null)
            IconButton(
              tooltip: 'Simpan sebagai playlist',
              icon: const Icon(Icons.playlist_add_rounded, color: Colors.white70, size: 28),
              onPressed: onSave,
            ),
          IconButton(
            tooltip: 'Putar acak',
            icon: Icon(Icons.shuffle_rounded, color: context.accent, size: 28),
            onPressed: songs.isEmpty ? null : () => play(shuffle: true),
          ),
          IconButton.filled(
            tooltip: 'Putar',
            style: IconButton.styleFrom(
                backgroundColor: context.accent, foregroundColor: Colors.black),
            iconSize: 32,
            icon: const Icon(Icons.play_arrow_rounded),
            onPressed: songs.isEmpty ? null : play,
          ),
        ],
      ),
    );
  }
}

/// Ikuti artis: rilisan barunya muncul di Beranda.
class _FollowButton extends StatelessWidget {
  final PlayerController controller;
  final Artist artist;
  const _FollowButton({required this.controller, required this.artist});

  @override
  Widget build(BuildContext context) {
    final follows = controller.follows;
    return ListenableBuilder(
      listenable: follows,
      builder: (context, _) {
        final following = follows.isFollowing(artist.name);
        return OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: following ? Colors.black : Colors.white,
            backgroundColor: following ? context.accent : Colors.transparent,
            side: BorderSide(color: following ? context.accent : Colors.white54),
            shape: const StadiumBorder(),
          ),
          icon: Icon(following ? Icons.check_rounded : Icons.person_add_alt_1_rounded, size: 18),
          label: Text(following ? 'Diikuti' : 'Ikuti'),
          onPressed: () {
            final messenger = ScaffoldMessenger.of(context);
            if (following) {
              follows.unfollow(artist.name);
            } else {
              follows.follow(artist.name, url: artist.url, artUrl: artist.artUrl);
              messenger.showSnackBar(const SnackBar(
                  content: Text('Rilisan baru artis ini akan muncul di Beranda'),
                  duration: Duration(seconds: 3)));
            }
          },
        );
      },
    );
  }
}

class _LoadError extends StatelessWidget {
  final Object error;
  final VoidCallback onRetry;
  const _LoadError({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('$error',
                  textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 12),
              FilledButton(onPressed: onRetry, child: const Text('Coba lagi')),
            ],
          ),
        ),
      );
}
