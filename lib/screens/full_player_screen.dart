import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../core/theme/app_theme.dart';
import '../models/song.dart';
import '../player/player_controller.dart';
import '../services/metadata_service.dart';
import '../services/youtube_source.dart';
import '../widgets/cover_image.dart';
import '../widgets/equalizer_sheet.dart';
import '../widgets/lyrics_view.dart';
import '../widgets/play_button_spinner.dart';
import '../widgets/player_sheets.dart';
import '../widgets/song_actions.dart';
import 'artist_screen.dart';
import 'lyric_card_screen.dart';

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
  Future<Lyrics>? _lyricsFuture;

  /// Posisi jari saat menggeser bar (ms). Seek baru dikirim saat dilepas.
  double? _dragMs;

  PlayerController get _c => widget.controller;
  AudioPlayer get _player => _c.player;

  /// Lirik diambil ulang hanya kalau lagunya berubah.
  Future<Lyrics> _lyricsFor(Song song) {
    if (_lyricsKey != song.key || _lyricsFuture == null) {
      _lyricsKey = song.key;
      _lyricsFuture = _c.metadata
          .lyrics(song.title, song.artist, durationSec: song.durationSec);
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
        height: MediaQuery.of(context).size.height * 0.85,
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
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(song.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white)),
                      Text(song.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 14, color: Colors.white.withValues(alpha: 0.7))),
                    ],
                  ),
                ),
                FutureBuilder<Lyrics>(
                  future: future,
                  builder: (context, snapshot) {
                    final lyrics = snapshot.data;
                    if (lyrics == null || identical(lyrics, Lyrics.notFound)) {
                      return const SizedBox.shrink();
                    }
                    return IconButton(
                      tooltip: 'Buat kartu lirik',
                      icon: const Icon(Icons.ios_share_rounded, color: Colors.white),
                      onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => LyricCardScreen(
                                  song: song, lyrics: lyrics, colors: _c.themeColors.value))),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: FutureBuilder<Lyrics>(
                future: future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator(color: Colors.white));
                  }
                  return LyricsView(
                      lyrics: snapshot.data ?? Lyrics.notFound, player: _player);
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
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Tutup',
                      icon: Icon(Icons.keyboard_arrow_down_rounded,
                          color: Colors.white.withValues(alpha: 0.8), size: 32),
                      onPressed: () => Navigator.pop(context),
                    ),
                    const Spacer(),
                    _abButton(),
                    // Equalizer memakai efek audio Android (belum ada di PC).
                    if (!YoutubeSource.isWindows)
                      IconButton(
                        tooltip: 'Equalizer',
                        icon: Icon(Icons.equalizer_rounded,
                            color: _c.equalizer.enabled ? context.accent : Colors.white70),
                        onPressed: () => showEqualizerSheet(context, _c),
                      ),
                    IconButton(
                      tooltip: 'Menu lagu',
                      icon: const Icon(Icons.more_vert_rounded, color: Colors.white70),
                      onPressed: () => showSongActions(context, _c, song),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: Container(
                      decoration: BoxDecoration(boxShadow: [
                        BoxShadow(
                            color: Colors.black.withValues(alpha: 0.35),
                            blurRadius: 16,
                            offset: const Offset(0, 8)),
                      ]),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: song.artUrl == null
                            ? Container(color: Colors.white10)
                            : Image(
                                image: ResizeImage(coverProvider(song.artUrl!), width: 900),
                                fit: BoxFit.cover,
                                gaplessPlayback: true,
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
                          GestureDetector(
                            onTap: () => openArtist(context, _c, song.artist),
                            child: Text(song.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 16, color: Colors.white.withValues(alpha: 0.7))),
                          ),
                          if (_c.currentStreamInfo != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                  _c.volumeCutDb == null
                                      ? _c.currentStreamInfo!
                                      : '${_c.currentStreamInfo!} · volume '
                                          '−${_c.volumeCutDb!.toStringAsFixed(1).replaceAll('.', ',')} dB',
                                  style: TextStyle(
                                      fontSize: 11, color: Colors.white.withValues(alpha: 0.45))),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Tambah ke playlist',
                      icon: const Icon(Icons.playlist_add_rounded, color: Colors.white70, size: 28),
                      onPressed: () => showAddToPlaylist(context, _c, song),
                    ),
                    IconButton(
                      icon: Icon(isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                          color: isFav ? context.accent : Colors.white70, size: 28),
                      onPressed: _c.toggleCurrentFavorite,
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                _buildSeekBar(),
                _buildControls(),
                const SizedBox(height: 24),
                _buildActions(song, color),
                const SizedBox(height: 10),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Ulangi A-B: ketuk untuk tandai A, ketuk lagi untuk B, ketuk ketiga mati.
  Widget _abButton() {
    final a = _c.abStart;
    final b = _c.abEnd;
    final active = a != null;
    final label = a == null
        ? 'A-B'
        : b == null
            ? 'A ${_fmt(a)} · B?'
            : '${_fmt(a)}-${_fmt(b)}';
    return Tooltip(
      message: a == null
          ? 'Ulangi A-B: tandai awal bagian'
          : b == null
              ? 'Ketuk lagi untuk menandai akhir bagian'
              : 'Ketuk untuk berhenti mengulang',
      child: TextButton(
        style: TextButton.styleFrom(
          foregroundColor: active ? Colors.black : Colors.white70,
          backgroundColor: active ? context.accent : Colors.white.withValues(alpha: 0.08),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          minimumSize: const Size(0, 34),
          shape: const StadiumBorder(),
        ),
        onPressed: _c.canSeek ? _c.markAB : null,
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
      ),
    );
  }

  Widget _buildSeekBar() {
    return StreamBuilder<Duration>(
      stream: _player.positionStream,
      builder: (context, snapshot) {
        // Selama lagu baru disiapkan, pemutar masih memegang lagu lama.
        final canSeek = _c.canSeek;
        final duration = _c.shownDuration;
        if (!canSeek) _dragMs = null;
        final drag = _dragMs;
        final position =
            drag != null ? Duration(milliseconds: drag.toInt()) : _c.shownPosition;
        final max = duration.inMilliseconds > 0 ? duration.inMilliseconds.toDouble() : 1.0;
        return Column(
          children: [
            SliderTheme(
              data: SliderThemeData(
                trackHeight: 4,
                activeTrackColor: Colors.white,
                inactiveTrackColor: Colors.white.withValues(alpha: 0.2),
                thumbColor: Colors.white,
                disabledActiveTrackColor: Colors.white,
                disabledInactiveTrackColor: Colors.white.withValues(alpha: 0.2),
                disabledThumbColor: Colors.white,
              ),
              child: Slider(
                min: 0,
                max: max,
                value: position.inMilliseconds.toDouble().clamp(0.0, max),
                onChanged: !canSeek ? null : (v) => setState(() => _dragMs = v),
                onChangeEnd: (v) {
                  _player.seek(Duration(milliseconds: v.toInt()));
                  setState(() => _dragMs = null);
                },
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

  /// Baris bawah: sleep timer, lirik karaoke, antrean.
  Widget _buildActions(Song song, Color color) {
    final timer = _c.sleepTimer;
    return ListenableBuilder(
      listenable: timer,
      builder: (context, _) {
        final remaining = timer.remaining;
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton.icon(
              onPressed: () => showSleepTimerSheet(context, _c),
              icon: Icon(Icons.bedtime_rounded,
                  color: timer.isActive ? context.accent : Colors.white70, size: 20),
              label: Text(
                  timer.isActive
                      ? (timer.isEndOfTrack
                          ? 'Akhir lagu'
                          : formatRemaining(remaining ?? Duration.zero))
                      : 'Timer',
                  style: TextStyle(
                      color: timer.isActive ? context.accent : Colors.white70)),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.12),
                  foregroundColor: Colors.white),
              onPressed: () => _showLyrics(song, color),
              icon: const Icon(Icons.lyrics_rounded, size: 20),
              label: const Text('Lirik', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            TextButton.icon(
              onPressed: () => showQueueSheet(context, _c),
              icon: const Icon(Icons.queue_music_rounded, color: Colors.white70, size: 20),
              label: const Text('Antrean', style: TextStyle(color: Colors.white70)),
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
        final hasNext = _c.canSkipNext;
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              iconSize: 28,
              tooltip: 'Acak antrean',
              icon: Icon(Icons.shuffle_rounded,
                  color: _c.shuffleEnabled
                      ? context.accent
                      : Colors.white.withValues(alpha: 0.7)),
              onPressed: _c.toggleShuffle,
            ),
            IconButton(
              iconSize: 40,
              icon: const Icon(Icons.skip_previous_rounded, color: Colors.white),
              onPressed: () => guarded(context, _c.skipPrevious),
            ),
            StreamBuilder<bool>(
              stream: _player.playingStream,
              builder: (context, snapshot) {
                final playing = snapshot.data ?? false;
                return Container(
                  height: 70,
                  width: 70,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: context.accent),
                  child: _c.isLoading
                      ? const PlayButtonSpinner(size: 70, color: Colors.black)
                      : IconButton(
                          iconSize: 40,
                          icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                              color: Colors.black),
                          onPressed: () => guarded(context, _c.togglePlay),
                        ),
                );
              },
            ),
            IconButton(
              iconSize: 40,
              icon: Icon(Icons.skip_next_rounded, color: hasNext ? Colors.white : Colors.white30),
              onPressed: hasNext ? () => guarded(context, _c.skipNext) : null,
            ),
            StreamBuilder<LoopMode>(
              stream: _player.loopModeStream,
              builder: (context, snapshot) {
                final one = (snapshot.data ?? LoopMode.off) == LoopMode.one;
                return IconButton(
                  iconSize: 28,
                  icon: Icon(one ? Icons.repeat_one_rounded : Icons.repeat_rounded,
                      color: one ? context.accent : Colors.white.withValues(alpha: 0.7)),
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
