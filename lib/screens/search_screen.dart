import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../models/song.dart';
import '../player/player_controller.dart';
import '../widgets/home_widgets.dart';
import '../widgets/song_tile.dart';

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
  List<Song> _results = [];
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
      final results = await widget.controller.search(query);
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
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_searching) {
      return const Center(child: CircularProgressIndicator(color: archiveAccentColor));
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
      itemBuilder: (context, i) => SongTile(
        song: _results[i],
        controller: widget.controller,
        onTap: () => widget.onPlaySong(_results[i]),
      ),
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
