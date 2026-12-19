import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:window_manager/window_manager.dart';

import '../core/theme/app_theme.dart';
import '../player/player_controller.dart';
import '../services/metadata_service.dart';
import '../services/desktop_window.dart';
import 'cover_image.dart';
import 'play_button_spinner.dart';
import 'player_sheets.dart';
import 'song_actions.dart';

/// Lebar jendela PC mulai memakai tata letak layar lebar.
const double desktopWideBreakpoint = 900;

String _fmt(Duration d) {
  final m = d.inMinutes;
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$m:$s';
}

/// Menu kiri versi layar lebar (pengganti tab bawah).
class DesktopSidebar extends StatelessWidget {
  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onSettings;
  const DesktopSidebar({
    super.key,
    required this.index,
    required this.onSelect,
    required this.onSettings,
  });

  @override
  Widget build(BuildContext context) {
    const items = [
      (Icons.home_outlined, Icons.home_rounded, 'Beranda'),
      (Icons.search_rounded, Icons.search_rounded, 'Cari'),
      (Icons.library_music_outlined, Icons.library_music_rounded, 'Koleksi'),
    ];
    return Container(
      width: 220,
      color: Colors.black.withValues(alpha: 0.35),
      padding: const EdgeInsets.fromLTRB(12, 20, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
            child: Row(
              children: [
                const Icon(Icons.graphic_eq_rounded, color: archiveAccentColor, size: 26),
                const SizedBox(width: 10),
                Text('ArchiveMusic',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Colors.white, fontWeight: FontWeight.bold)),
              ],
            ),
          ),
          for (var i = 0; i < items.length; i++)
            _SideItem(
              icon: i == index ? items[i].$2 : items[i].$1,
              label: items[i].$3,
              selected: i == index,
              onTap: () => onSelect(i),
            ),
          const Spacer(),
          _SideItem(
            icon: Icons.subtitles_outlined,
            label: 'Lirik desktop',
            onTap: () => DesktopWindow.instance.setCompact(CompactMode.lyrics),
          ),
          _SideItem(
            icon: Icons.picture_in_picture_alt_rounded,
            label: 'Jendela mini',
            onTap: () => DesktopWindow.instance.setMini(true),
          ),
          _SideItem(
            icon: Icons.settings_outlined,
            label: 'Pengaturan',
            onTap: onSettings,
          ),
        ],
      ),
    );
  }
}

class _SideItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _SideItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected ? Colors.white : Colors.white60;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected ? Colors.white.withValues(alpha: 0.08) : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              children: [
                Icon(icon, color: selected ? context.accent : color, size: 22),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(label,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: color,
                          fontWeight: selected ? FontWeight.bold : FontWeight.w500)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tombol putar/jeda bulat yang ikut status pemutar.
class _PlayPauseButton extends StatelessWidget {
  final PlayerController c;
  final double size;
  const _PlayPauseButton({required this.c, required this.size});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<bool>(
      stream: c.player.playingStream,
      builder: (context, snapshot) {
        final playing = snapshot.data ?? false;
        return SizedBox(
          width: size,
          height: size,
          child: DecoratedBox(
            decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
            child: c.isLoading
                ? PlayButtonSpinner(size: size, color: Colors.black)
                : IconButton(
                    padding: EdgeInsets.zero,
                    iconSize: size * 0.6,
                    tooltip: playing ? 'Jeda (Spasi)' : 'Putar (Spasi)',
                    icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        color: Colors.black),
                    onPressed: () => guarded(context, c.togglePlay),
                  ),
          ),
        );
      },
    );
  }
}

/// Baris pemutar bawah versi layar lebar, seperti aplikasi musik desktop.
class DesktopPlayerBar extends StatelessWidget {
  final PlayerController controller;
  final VoidCallback onOpenFull;
  const DesktopPlayerBar({super.key, required this.controller, required this.onOpenFull});

  PlayerController get _c => controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _c,
      builder: (context, _) {
        final song = _c.currentSong;
        if (song == null) return const SizedBox.shrink();
        return Container(
          height: 84,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: Color.alphaBlend(
                _c.dominantColor.withValues(alpha: 0.18), const Color(0xFF111111)),
            border: const Border(top: BorderSide(color: Colors.white10)),
          ),
          child: Row(
            children: [
              // Kiri: lagu
              Expanded(
                flex: 3,
                child: InkWell(
                  onTap: onOpenFull,
                  borderRadius: BorderRadius.circular(6),
                  child: Row(
                    children: [
                      CoverImage(url: song.artUrl, fallbackTitle: song.title, size: 56, radius: 4),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(song.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white, fontWeight: FontWeight.w600)),
                            const SizedBox(height: 2),
                            Text(song.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white60, fontSize: 12.5)),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Suka',
                        icon: Icon(
                          _c.isCurrentFavorite
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          color: _c.isCurrentFavorite ? context.accent : Colors.white60,
                          size: 20,
                        ),
                        onPressed: _c.toggleCurrentFavorite,
                      ),
                    ],
                  ),
                ),
              ),
              // Tengah: kontrol + progres
              Expanded(flex: 4, child: _centerControls(context)),
              // Kanan: lirik/pemutar penuh, antrean, timer, jendela mini
              Expanded(
                flex: 3,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    IconButton(
                      tooltip: 'Pemutar penuh & lirik',
                      icon: const Icon(Icons.lyrics_outlined, color: Colors.white70, size: 20),
                      onPressed: onOpenFull,
                    ),
                    IconButton(
                      tooltip: 'Antrean',
                      icon: const Icon(Icons.queue_music_rounded, color: Colors.white70, size: 20),
                      onPressed: () => showQueueSheet(context, _c),
                    ),
                    ListenableBuilder(
                      listenable: _c.sleepTimer,
                      builder: (context, _) => IconButton(
                        tooltip: 'Timer tidur',
                        icon: Icon(Icons.bedtime_outlined,
                            color: _c.sleepTimer.isActive ? context.accent : Colors.white70,
                            size: 20),
                        onPressed: () => showSleepTimerSheet(context, _c),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Lirik desktop',
                      icon: const Icon(Icons.subtitles_outlined, color: Colors.white70, size: 20),
                      onPressed: () => DesktopWindow.instance.setCompact(CompactMode.lyrics),
                    ),
                    IconButton(
                      tooltip: 'Jendela mini',
                      icon: const Icon(Icons.picture_in_picture_alt_rounded,
                          color: Colors.white70, size: 20),
                      onPressed: () => DesktopWindow.instance.setMini(true),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _centerControls(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        StreamBuilder<LoopMode>(
          stream: _c.player.loopModeStream,
          builder: (context, snapshot) {
            final one = (snapshot.data ?? LoopMode.off) == LoopMode.one;
            final hasNext = _c.canSkipNext;
            return Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Acak antrean',
                  icon: Icon(Icons.shuffle_rounded,
                      size: 20,
                      color: _c.shuffleEnabled ? context.accent : Colors.white60),
                  onPressed: _c.toggleShuffle,
                ),
                IconButton(
                  tooltip: 'Sebelumnya (Ctrl+←)',
                  icon: const Icon(Icons.skip_previous_rounded, color: Colors.white, size: 26),
                  onPressed: () => guarded(context, _c.skipPrevious),
                ),
                const SizedBox(width: 6),
                _PlayPauseButton(c: _c, size: 36),
                const SizedBox(width: 6),
                IconButton(
                  tooltip: 'Berikutnya (Ctrl+→)',
                  icon: Icon(Icons.skip_next_rounded,
                      color: hasNext ? Colors.white : Colors.white30, size: 26),
                  onPressed: hasNext ? () => guarded(context, _c.skipNext) : null,
                ),
                IconButton(
                  tooltip: 'Ulangi lagu ini',
                  icon: Icon(one ? Icons.repeat_one_rounded : Icons.repeat_rounded,
                      size: 20, color: one ? context.accent : Colors.white60),
                  onPressed: _c.toggleRepeatOne,
                ),
              ],
            );
          },
        ),
        _DesktopSeekBar(c: _c),
      ],
    );
  }
}

class _DesktopSeekBar extends StatefulWidget {
  final PlayerController c;
  const _DesktopSeekBar({required this.c});

  @override
  State<_DesktopSeekBar> createState() => _DesktopSeekBarState();
}

class _DesktopSeekBarState extends State<_DesktopSeekBar> {
  double? _dragMs;

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    return StreamBuilder<Duration>(
      stream: c.player.positionStream,
      builder: (context, _) {
        final canSeek = c.canSeek;
        if (!canSeek) _dragMs = null;
        final duration = c.shownDuration;
        final drag = _dragMs;
        final position = drag != null ? Duration(milliseconds: drag.toInt()) : c.shownPosition;
        final max = duration.inMilliseconds > 0 ? duration.inMilliseconds.toDouble() : 1.0;
        const time = TextStyle(color: Colors.white54, fontSize: 11);
        return Row(
          children: [
            SizedBox(width: 40, child: Text(_fmt(position), textAlign: TextAlign.right, style: time)),
            Expanded(
              child: SliderTheme(
                data: SliderThemeData(
                  trackHeight: 3,
                  overlayShape: SliderComponentShape.noOverlay,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                  activeTrackColor: Colors.white,
                  inactiveTrackColor: Colors.white24,
                  thumbColor: Colors.white,
                  disabledActiveTrackColor: Colors.white,
                  disabledInactiveTrackColor: Colors.white24,
                  disabledThumbColor: Colors.white,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Slider(
                    min: 0,
                    max: max,
                    value: position.inMilliseconds.toDouble().clamp(0.0, max),
                    onChanged: !canSeek ? null : (v) => setState(() => _dragMs = v),
                    onChangeEnd: (v) {
                      c.player.seek(Duration(milliseconds: v.toInt()));
                      setState(() => _dragMs = null);
                    },
                  ),
                ),
              ),
            ),
            SizedBox(width: 40, child: Text(_fmt(duration), style: time)),
          ],
        );
      },
    );
  }
}

/// Isi jendela mini: kecil, tanpa bingkai, bisa diseret, selalu di atas.
class DesktopMiniPlayer extends StatelessWidget {
  final PlayerController controller;
  const DesktopMiniPlayer({super.key, required this.controller});

  PlayerController get _c => controller;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: ListenableBuilder(
        listenable: _c,
        builder: (context, _) {
          final song = _c.currentSong;
          final bg = Color.alphaBlend(
              _c.dominantColor.withValues(alpha: 0.45), const Color(0xFF141414));
          return DragToMoveArea(
            child: Container(
              color: bg,
              child: Column(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 8, 4, 6),
                      child: Row(
                        children: [
                          CoverImage(
                              url: song?.artUrl,
                              fallbackTitle: song?.title ?? 'ArchiveMusic',
                              size: 64,
                              radius: 6),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(song?.title ?? 'Belum ada lagu',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: Colors.white, fontWeight: FontWeight.w600)),
                                Text(song?.artist ?? 'ArchiveMusic',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        const TextStyle(color: Colors.white70, fontSize: 12)),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    _miniButton(Icons.skip_previous_rounded, 'Sebelumnya',
                                        song == null ? null : () => guarded(context, _c.skipPrevious)),
                                    const SizedBox(width: 4),
                                    if (song != null) _PlayPauseButton(c: _c, size: 30),
                                    const SizedBox(width: 4),
                                    _miniButton(Icons.skip_next_rounded, 'Berikutnya',
                                        song == null || !_c.canSkipNext
                                            ? null
                                            : () => guarded(context, _c.skipNext)),
                                    const Spacer(),
                                    _miniButton(Icons.subtitles_outlined, 'Lirik desktop',
                                        () => DesktopWindow.instance.setCompact(CompactMode.lyrics)),
                                    _miniButton(
                                      _c.isCurrentFavorite
                                          ? Icons.favorite_rounded
                                          : Icons.favorite_border_rounded,
                                      'Suka',
                                      song == null ? null : _c.toggleCurrentFavorite,
                                      color: _c.isCurrentFavorite ? context.accent : null,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              _miniButton(Icons.open_in_full_rounded, 'Jendela biasa',
                                  () => DesktopWindow.instance.setMini(false)),
                              _miniButton(
                                  Icons.close_rounded,
                                  DesktopWindow.instance.closeToTray.value &&
                                          DesktopWindow.instance.trayReady
                                      ? 'Sembunyikan ke tray'
                                      : 'Tutup',
                                  () => windowManager.close()),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (song != null)
                    StreamBuilder<Duration>(
                      stream: _c.player.positionStream,
                      builder: (context, _) {
                        final dur = _c.shownDuration.inMilliseconds;
                        final value = dur > 0
                            ? (_c.shownPosition.inMilliseconds / dur).clamp(0.0, 1.0)
                            : 0.0;
                        return LinearProgressIndicator(
                          value: value,
                          minHeight: 2,
                          backgroundColor: Colors.white12,
                          valueColor: const AlwaysStoppedAnimation(Colors.white),
                        );
                      },
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _miniButton(IconData icon, String tooltip, VoidCallback? onPressed, {Color? color}) {
    return IconButton(
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 28, height: 28),
      iconSize: 20,
      icon: Icon(icon, color: onPressed == null ? Colors.white30 : (color ?? Colors.white)),
      onPressed: onPressed,
    );
  }
}

/// Lirik desktop: bilah lebar yang selalu di atas, menampilkan baris lirik
/// yang sedang dinyanyikan (besar) dan baris berikutnya (kecil).
class DesktopLyricsBar extends StatefulWidget {
  final PlayerController controller;
  const DesktopLyricsBar({super.key, required this.controller});

  @override
  State<DesktopLyricsBar> createState() => _DesktopLyricsBarState();
}

class _DesktopLyricsBarState extends State<DesktopLyricsBar> {
  String? _key;
  Future<Lyrics>? _lyrics;

  PlayerController get _c => widget.controller;

  Future<Lyrics>? _lyricsFor(PlayerController c) {
    final song = c.currentSong;
    if (song == null) return null;
    if (song.key != _key) {
      _key = song.key;
      _lyrics = c.metadata.lyrics(song.title, song.artist, durationSec: song.durationSec);
    }
    return _lyrics;
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: ListenableBuilder(
        listenable: _c,
        builder: (context, _) {
          final song = _c.currentSong;
          final future = _lyricsFor(_c);
          final bg = Color.alphaBlend(
              _c.dominantColor.withValues(alpha: 0.35), const Color(0xFF0E0E0E));
          return DragToMoveArea(
            child: Container(
              color: bg,
              padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: song == null
                        ? _lines(context, 'Belum ada lagu', 'Putar lagu untuk melihat lirik')
                        : FutureBuilder<Lyrics>(
                            future: future,
                            builder: (context, snap) {
                              final lyrics = snap.data;
                              if (lyrics == null) {
                                return _lines(context, song.title, 'Memuat lirik...');
                              }
                              if (!lyrics.hasSynced) {
                                return _lines(context, song.title,
                                    '${song.artist} · lirik bersinkron tidak tersedia');
                              }
                              return _synced(context, lyrics.synced!, song.title, song.artist);
                            },
                          ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (song != null) _PlayPauseButton(c: _c, size: 30),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _smallButton(Icons.open_in_full_rounded, 'Jendela biasa',
                              () => DesktopWindow.instance.setCompact(null)),
                          _smallButton(Icons.picture_in_picture_alt_rounded, 'Jendela mini',
                              () => DesktopWindow.instance.setCompact(CompactMode.mini)),
                          _smallButton(Icons.close_rounded, 'Sembunyikan',
                              () => windowManager.close()),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _synced(BuildContext context, List<LyricLine> lines, String title, String artist) {
    return StreamBuilder<Duration>(
      stream: _c.player.positionStream,
      builder: (context, _) {
        final i = Lyrics.indexAt(_c.shownPosition, lines);
        // Sebelum baris pertama: tampilkan judul, baris pertama jadi "berikutnya".
        String text(int k) => k >= 0 && k < lines.length ? lines[k].text : '';
        final now = i < 0 ? '$title · $artist' : text(i);
        return _lines(context, now.isEmpty ? '♪' : now, text(i + 1));
      },
    );
  }

  Widget _lines(BuildContext context, String main, String next) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: Text(main,
              key: ValueKey(main),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold, height: 1.2)),
        ),
        const SizedBox(height: 4),
        Text(next,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white54, fontSize: 14)),
      ],
    );
  }

  Widget _smallButton(IconData icon, String tooltip, VoidCallback onPressed) {
    return IconButton(
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 26, height: 26),
      iconSize: 16,
      icon: Icon(icon, color: Colors.white70),
      onPressed: onPressed,
    );
  }
}
