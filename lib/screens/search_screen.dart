import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../models/song.dart';
import '../player/player_controller.dart';
import '../services/youtube_source.dart';
import '../widgets/cover_image.dart';
import '../widgets/home_widgets.dart';
import '../widgets/song_tile.dart';
import 'artist_screen.dart';

enum _Kind { songs, albums, artists }

/// Pencarian YouTube Music dengan daftar hasil, riwayat pencarian,
/// dan kategori untuk dijelajahi.
class SearchScreen extends StatefulWidget {
  final PlayerController controller;
  final ValueChanged<Song> onPlaySong;
  const SearchScreen({super.key, required this.controller, required this.onPlaySong});

  @override
  State<SearchScreen> createState() => SearchScreenState();
}

class SearchScreenState extends State<SearchScreen> {
  final TextEditingController _text = TextEditingController();
  _Kind _kind = _Kind.songs;

  /// Song, Album, atau Artist, sesuai [_kind].
  List<Object> _results = [];
  List<String> _history = [];
  bool _searching = false;
  bool _hasSearched = false;
  String? _error;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    widget.controller.storage.loadSearchHistory().then((h) {
      if (mounted) setState(() => _history = h);
    });
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// Dipanggil dari luar (mis. kartu kategori di Beranda).
  void searchFor(String query) {
    _text.text = query;
    _search();
  }

  void _clear() {
    _text.clear();
    setState(() {
      _results = [];
      _hasSearched = false;
      _error = null;
    });
  }

  Future<void> _rememberQuery(String query) async {
    _history.remove(query);
    _history.insert(0, query);
    if (_history.length > 10) _history = _history.sublist(0, 10);
    await widget.controller.storage.saveSearchHistory(_history);
  }

  Future<void> _search() async {
    final query = _text.text.trim();
    if (query.isEmpty) return;
    FocusScope.of(context).unfocus();
    final id = ++_requestId;
    setState(() {
      _searching = true;
      _hasSearched = true;
      _error = null;
    });
    _rememberQuery(query);
    try {
      final source = widget.controller.source;
      final List<Object> results = await switch (_kind) {
        _Kind.songs => widget.controller.search(query),
        _Kind.albums => source.searchAlbums(query),
        _Kind.artists => source.searchArtists(query),
      };
      if (!mounted || id != _requestId) return;
      setState(() => _results = results);
    } catch (e) {
      if (!mounted || id != _requestId) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted && id == _requestId) setState(() => _searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Text("Cari",
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white)),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _text,
              style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w500),
              textInputAction: TextInputAction.search,
              cursorColor: Colors.black,
              decoration: InputDecoration(
                filled: true,
                fillColor: Colors.white,
                hintText: 'Lagu atau artis apa yang ingin kamu dengar?',
                hintStyle: const TextStyle(color: Colors.black45, fontSize: 14),
                prefixIcon: const Icon(Icons.search_rounded, color: Colors.black87),
                suffixIcon: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _text,
                  builder: (context, value, _) => value.text.isEmpty
                      ? const SizedBox.shrink()
                      : IconButton(
                          icon: const Icon(Icons.close_rounded, color: Colors.black54),
                          onPressed: _clear,
                        ),
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
              onSubmitted: (_) => _search(),
            ),
          ),
          if (_hasSearched) _buildKinds(),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildKinds() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Wrap(
        spacing: 8,
        children: [
          for (final (kind, label) in const [
            (_Kind.songs, 'Lagu'),
            (_Kind.albums, 'Album'),
            (_Kind.artists, 'Artis'),
          ])
            ChoiceChip(
              label: Text(label),
              selected: _kind == kind,
              showCheckmark: false,
              selectedColor: context.accent,
              backgroundColor: Colors.white10,
              side: BorderSide.none,
              labelStyle: TextStyle(color: _kind == kind ? Colors.black : Colors.white),
              onSelected: (_) {
                if (_kind == kind) return;
                setState(() {
                  _kind = kind;
                  _results = [];
                });
                _search();
              },
            ),
        ],
      ),
    );
  }

  Widget _resultTile(Object item) {
    final c = widget.controller;
    Widget tile(String title, String subtitle, String? art, double radius, VoidCallback onTap) =>
        ListTile(
          leading: CoverImage(url: art, fallbackTitle: title, size: 52, radius: radius),
          title: Text(title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500)),
          subtitle: Text(subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white54, fontSize: 13)),
          trailing: const Icon(Icons.chevron_right_rounded, color: Colors.white38),
          onTap: onTap,
        );
    return switch (item) {
      Album album => tile(album.title, 'Album · ${album.artist}', album.artUrl, 6,
          () => openAlbum(context, c, album)),
      Artist artist =>
        tile(artist.name, 'Artis', artist.artUrl, 26, () => openArtist(context, c, artist.name)),
      Song song => SongTile(song: song, controller: c, onTap: () => widget.onPlaySong(song)),
      _ => const SizedBox.shrink(),
    };
  }

  Widget _buildBody() {
    if (_searching) {
      return Center(child: CircularProgressIndicator(color: context.accent));
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_error!,
              textAlign: TextAlign.center, style: const TextStyle(color: Colors.redAccent)),
        ),
      );
    }
    if (_hasSearched && _results.isEmpty) {
      return const Center(
        child: Text('Tidak ada hasil. Coba kata kunci lain.',
            style: TextStyle(color: Colors.white38)),
      );
    }
    if (_results.isEmpty) return _buildBrowse();

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 90),
      itemCount: _results.length,
      itemBuilder: (context, i) => _resultTile(_results[i]),
    );
  }

  /// Tampilan awal: riwayat pencarian + semua kategori.
  Widget _buildBrowse() {
    return ListView(
      padding: const EdgeInsets.only(bottom: 100),
      children: [
        if (_history.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text('Pencarian terakhir',
                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _history
                  .map((q) => ActionChip(
                        label: Text(q),
                        labelStyle: const TextStyle(color: Colors.white, fontSize: 13),
                        backgroundColor: Colors.white.withValues(alpha: 0.08),
                        side: BorderSide.none,
                        shape: const StadiumBorder(),
                        avatar: const Icon(Icons.history_rounded, size: 16, color: Colors.white54),
                        onPressed: () => searchFor(q),
                      ))
                  .toList(),
            ),
          ),
          const SizedBox(height: 16),
        ],
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Text('Jelajahi semua',
              style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        ),
        GenreGrid(onSelect: searchFor),
      ],
    );
  }
}
