import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../core/theme/app_theme.dart';
import '../models/song.dart';
import '../player/player_controller.dart';

/// Layar pemutar penuh. Semua data diambil langsung dari controller,
/// jadi judul, cover, warna, dan favorit ikut berubah saat lagu ganti.
class FullPlayerScreen extends StatefulWidget {
  final PlayerController controller;
  const FullPlayerScreen({super.key, required this.controller});

  @override
  State<FullPlayerScreen> createState() => _FullPlayerScreenState();
}

class _FullPlayerScreenState extends State<FullPlayerScreen> {
  String? _lyricsKey;
  Future<String>? _lyricsFuture;

  PlayerController get _c => widget.controller;
  AudioPlayer get _player => _c.player;

  /// Lirik diambil ulang hanya kalau lagunya berubah.
  Future<String> _lyricsFor(Song song) {
    if (_lyricsKey != song.key || _lyricsFuture == null) {
      _lyricsKey = song.key;
      _lyricsFuture = _c.metadata.lyrics(song.title, song.artist);
    }
    return _lyricsFuture!;
  }

  void _showLyrics(Song song, Color color) {
    final future = _lyricsFor(song);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: color.withValues(alpha: 0.95),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.75,
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 5,
                decoration: BoxDecoration(
                    color: Colors.white54, borderRadius: BorderRadius.circular(10)),
              ),
            ),
            const SizedBox(height: 20),
            Text(song.title,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white)),
            const SizedBox(height: 20),
            Expanded(
              child: FutureBuilder<String>(
                future: future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator(color: Colors.white));
                  }
                  return SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Text(snapshot.data ?? "",
                        style: const TextStyle(
                            color: Colors.white, fontSize: 18, height: 1.6, fontWeight: FontWeight.w500)),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _fmt(Duration d) {
    final mins = d.inMinutes;
    final secs = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return "$mins:$secs";
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _c,
      builder: (context, _) {
        final song = _c.currentSong;
        if (song == null) return const SizedBox.shrink();
        final color = _c.dominantColor;
        final isFav = _c.isCurrentFavorite;

        return Container(
          height: MediaQuery.of(context).size.height * 0.95,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [color, const Color(0xFF0A0A0A)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Column(
              children: [
                IconButton(
                  icon: Icon(Icons.keyboard_arrow_down_rounded,
                      color: Colors.white.withValues(alpha: 0.8), size: 32),
                  onPressed: () => Navigator.pop(context),
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: Container(
                      decoration: BoxDecoration(boxShadow: [
                        BoxShadow(
                            color: color.withValues(alpha: 0.4),
                            blurRadius: 30,
                            spreadRadius: 5,
                            offset: const Offset(0, 10)),
                      ]),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: song.artUrl == null
                            ? Container(color: Colors.white10)
                            : Image.network(song.artUrl!,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(color: Colors.white10)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 32),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(song.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white)),
                          Text(song.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 16, color: Colors.white.withValues(alpha: 0.7))),
                          if (_c.currentStreamInfo != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(_c.currentStreamInfo!,
                                  style: TextStyle(
                                      fontSize: 11, color: Colors.white.withValues(alpha: 0.45))),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                          color: isFav ? archiveAccentColor : Colors.white70, size: 28),
                      onPressed: _c.toggleCurrentFavorite,
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                _buildSeekBar(),
                _buildControls(),
                const SizedBox(height: 24),
                GestureDetector(
                  onTap: () => _showLyrics(song, color),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                    decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(20)),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.lyrics_rounded, color: Colors.white, size: 20),
                        SizedBox(width: 8),
                        Text("Tampilkan Lirik",
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSeekBar() {
    return StreamBuilder<Duration>(
      stream: _player.positionStream,
      builder: (context, snapshot) {
        final position = snapshot.data ?? Duration.zero;
        final duration = _player.duration ?? Duration.zero;
        final max = duration.inMilliseconds > 0 ? duration.inMilliseconds.toDouble() : 1.0;
        return Column(
          children: [
            SliderTheme(
              data: SliderThemeData(
                trackHeight: 4,
                activeTrackColor: Colors.white,
                inactiveTrackColor: Colors.white.withValues(alpha: 0.2),
                thumbColor: Colors.white,
              ),
              child: Slider(
                min: 0,
                max: max,
                value: position.inMilliseconds.toDouble().clamp(0.0, max),
                onChanged: (v) => _player.seek(Duration(milliseconds: v.toInt())),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(_fmt(position), style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 12)),
                Text(_fmt(duration), style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 12)),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildControls() {
    return StreamBuilder<SequenceState?>(
      stream: _player.sequenceStateStream,
      builder: (context, _) {
        final hasPrevious = _player.hasPrevious;
        final hasNext = _player.hasNext;
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            StreamBuilder<bool>(
              stream: _player.shuffleModeEnabledStream,
              builder: (context, snapshot) {
                final on = snapshot.data ?? false;
                return IconButton(
                  iconSize: 28,
                  tooltip: 'Acak antrean',
                  icon: Icon(Icons.shuffle_rounded,
                      color: on ? archiveAccentColor : Colors.white.withValues(alpha: 0.7)),
                  onPressed: _c.toggleShuffle,
                );
              },
            ),
            IconButton(
              iconSize: 40,
              icon: Icon(Icons.skip_previous_rounded,
                  color: hasPrevious ? Colors.white : Colors.white30),
              onPressed: hasPrevious ? _player.seekToPrevious : null,
            ),
            StreamBuilder<bool>(
              stream: _player.playingStream,
              builder: (context, snapshot) {
                final playing = snapshot.data ?? false;
                return Container(
                  height: 70,
                  width: 70,
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: archiveAccentColor),
                  child: IconButton(
                    iconSize: 40,
                    icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        color: Colors.black),
                    onPressed: playing ? _player.pause : _player.play,
                  ),
                );
              },
            ),
            IconButton(
              iconSize: 40,
              icon: Icon(Icons.skip_next_rounded, color: hasNext ? Colors.white : Colors.white30),
              onPressed: hasNext ? _player.seekToNext : null,
            ),
            StreamBuilder<LoopMode>(
              stream: _player.loopModeStream,
              builder: (context, snapshot) {
                final one = (snapshot.data ?? LoopMode.off) == LoopMode.one;
                return IconButton(
                  iconSize: 28,
                  icon: Icon(one ? Icons.repeat_one_rounded : Icons.repeat_rounded,
                      color: one ? archiveAccentColor : Colors.white.withValues(alpha: 0.7)),
                  onPressed: _c.toggleRepeatOne,
                );
              },
            ),
          ],
        );
      },
    );
  }
}
