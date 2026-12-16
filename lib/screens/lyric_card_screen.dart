import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../models/song.dart';
import '../services/metadata_service.dart';
import '../widgets/cover_image.dart';
import '../widgets/share_card.dart';

/// Pilih beberapa baris lirik lalu bagikan sebagai gambar.
class LyricCardScreen extends StatefulWidget {
  final Song song;
  final Lyrics lyrics;
  final AppColors colors;
  const LyricCardScreen(
      {super.key, required this.song, required this.lyrics, required this.colors});

  @override
  State<LyricCardScreen> createState() => _LyricCardScreenState();
}

class _LyricCardScreenState extends State<LyricCardScreen> {
  static const _maxLines = 5;

  final GlobalKey _cardKey = GlobalKey();
  late final List<String> _lines = (widget.lyrics.synced?.map((l) => l.text) ??
          widget.lyrics.plain.split('\n'))
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList();

  /// Baris terpilih selalu berurutan: [_start, _end].
  int _start = 0;
  int _end = 0;
  bool _sharing = false;

  /// Ketuk baris di sebelah pilihan untuk menambah, di ujung pilihan untuk
  /// mengurangi, dan di tempat lain untuk mulai dari sana.
  void _tap(int i) {
    setState(() {
      final count = _end - _start + 1;
      if (i == _end + 1 && count < _maxLines) {
        _end = i;
      } else if (i == _start - 1 && count < _maxLines) {
        _start = i;
      } else if (count > 1 && i == _end) {
        _end--;
      } else if (count > 1 && i == _start) {
        _start++;
      } else {
        _start = _end = i;
      }
    });
  }

  Future<void> _share() async {
    setState(() => _sharing = true);
    await shareAsImage(context, _cardKey,
        fileName: 'lirik-archivemusic.png',
        text: '${widget.song.title} - ${widget.song.artist} 🎶');
    if (mounted) setState(() => _sharing = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: const Text('Kartu lirik'),
      ),
      body: _lines.isEmpty
          ? const Center(
              child: Text('Lagu ini tidak punya lirik.',
                  style: TextStyle(color: Colors.white54)))
          : SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                    child: RepaintBoundary(key: _cardKey, child: _card()),
                  ),
                  const Text('Pilih sampai 5 baris yang berurutan',
                      style: TextStyle(color: Colors.white54, fontSize: 13)),
                  const SizedBox(height: 4),
                  Expanded(
                    child: ListView.builder(
                      itemCount: _lines.length,
                      itemBuilder: (context, i) {
                        final selected = i >= _start && i <= _end;
                        return ListTile(
                          dense: true,
                          selected: selected,
                          selectedTileColor: Colors.white10,
                          title: Text(_lines[i],
                              style: TextStyle(
                                  fontSize: 15,
                                  color: selected ? widget.colors.accent : Colors.white70)),
                          onTap: () => _tap(i),
                        );
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: widget.colors.accent,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: _sharing ? null : _share,
                        icon: const Icon(Icons.ios_share_rounded),
                        label: const Text('Bagikan / simpan gambar',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _card() {
    final song = widget.song;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          colors: [widget.colors.ambient, const Color(0xFF0A0A0A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CoverImage(url: song.artUrl, fallbackTitle: song.title, size: 48),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(song.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                    Text(song.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white60, fontSize: 13)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          for (final line in _lines.sublist(_start, _end + 1))
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(line,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      height: 1.25,
                      fontWeight: FontWeight.w800)),
            ),
          const SizedBox(height: 14),
          const BrandMark(),
        ],
      ),
    );
  }
}
