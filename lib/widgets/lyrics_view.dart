import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../services/metadata_service.dart';

/// Lirik karaoke: baris yang sedang dinyanyikan menyala dan otomatis
/// digulir ke tengah. Ketuk baris untuk lompat ke bagian itu.
/// Kalau lagu tidak punya lirik sinkron, tampil lirik biasa.
class LyricsView extends StatefulWidget {
  final Lyrics lyrics;
  final AudioPlayer player;
  const LyricsView({super.key, required this.lyrics, required this.player});

  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<LyricsView> {
  static const _lineHeight = 64.0;
  final ScrollController _scroll = ScrollController();
  int _current = -1;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  int _indexAt(Duration pos, List<LyricLine> lines) {
    // Sedikit lebih awal (200 ms) supaya terasa pas dengan suara.
    final p = pos + const Duration(milliseconds: 200);
    var i = -1;
    for (var j = 0; j < lines.length; j++) {
      if (lines[j].time <= p) {
        i = j;
      } else {
        break;
      }
    }
    return i;
  }

  void _follow(int index, double viewport) {
    if (index == _current || !_scroll.hasClients) return;
    _current = index;
    final target = (index * _lineHeight) - viewport / 2 + _lineHeight / 2;
    _scroll.animateTo(
      target.clamp(0.0, _scroll.position.maxScrollExtent),
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final synced = widget.lyrics.synced;
    if (synced == null || synced.isEmpty) {
      return SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Text(widget.lyrics.plain,
            style: const TextStyle(
                color: Colors.white, fontSize: 18, height: 1.6, fontWeight: FontWeight.w500)),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) => StreamBuilder<Duration>(
        stream: widget.player.positionStream,
        builder: (context, snapshot) {
          final index = _indexAt(snapshot.data ?? Duration.zero, synced);
          WidgetsBinding.instance
              .addPostFrameCallback((_) => _follow(index, constraints.maxHeight));
          return ListView.builder(
            controller: _scroll,
            itemExtent: _lineHeight,
            padding: EdgeInsets.symmetric(vertical: constraints.maxHeight / 2 - _lineHeight / 2),
            itemCount: synced.length,
            itemBuilder: (context, i) {
              final active = i == index;
              final passed = i < index;
              final text = synced[i].text.isEmpty ? '♪' : synced[i].text;
              return GestureDetector(
                onTap: () => widget.player.seek(synced[i].time),
                behavior: HitTestBehavior.opaque,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 250),
                    style: TextStyle(
                      fontSize: active ? 24 : 20,
                      height: 1.25,
                      fontWeight: FontWeight.w800,
                      color: active
                          ? Colors.white
                          : Colors.white.withValues(alpha: passed ? 0.35 : 0.5),
                    ),
                    child: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
