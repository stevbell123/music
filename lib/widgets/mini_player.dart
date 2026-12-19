import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../player/player_controller.dart';
import 'cover_image.dart';
import 'play_button_spinner.dart';
import 'song_actions.dart';

/// Mini player ala Spotify: warna mengikuti cover, garis progres tipis.
/// Tanpa bayangan blur supaya ringan di HP kelas bawah.
class MiniPlayer extends StatelessWidget {
  final PlayerController controller;
  final VoidCallback onTap;
  const MiniPlayer({super.key, required this.controller, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final song = controller.currentSong;
        if (song == null) return const SizedBox.shrink();
        final bg = Color.alphaBlend(
            controller.dominantColor.withValues(alpha: 0.45), const Color(0xFF181818));

        return _SwipeToSkip(
          onTap: onTap,
          onNext: () => guarded(context, controller.skipNext),
          onPrevious: () => guarded(context, controller.previousTrack),
          child: Container(
            margin: const EdgeInsets.fromLTRB(8, 0, 8, 6),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(8),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 4, 6),
                  child: Row(
                    children: [
                      CoverImage(url: song.artUrl, fallbackTitle: song.title, size: 42, radius: 4),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(song.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13.5)),
                            Text(song.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.7), fontSize: 12)),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          controller.isCurrentFavorite
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          color: controller.isCurrentFavorite
                              ? context.accent
                              : Colors.white70,
                          size: 22,
                        ),
                        onPressed: controller.toggleCurrentFavorite,
                      ),
                      StreamBuilder<bool>(
                        stream: controller.player.playingStream,
                        builder: (context, snapshot) {
                          if (controller.isLoading) {
                            return const PlayButtonSpinner(size: 48, color: Colors.white);
                          }
                          final playing = snapshot.data ?? false;
                          return IconButton(
                            icon: Icon(
                                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: 30),
                            onPressed: () => guarded(context, controller.togglePlay),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                StreamBuilder<Duration>(
                  stream: controller.player.positionStream,
                  builder: (context, snapshot) {
                    final pos = controller.shownPosition;
                    final dur = controller.shownDuration;
                    final value = dur.inMilliseconds > 0
                        ? (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0)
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
    );
  }
}

/// Usap ke kiri = lagu berikutnya, ke kanan = lagu sebelumnya.
/// Isi mini player ikut bergeser mengikuti jari.
class _SwipeToSkip extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final VoidCallback onNext;
  final VoidCallback onPrevious;
  const _SwipeToSkip({
    required this.child,
    required this.onTap,
    required this.onNext,
    required this.onPrevious,
  });

  @override
  State<_SwipeToSkip> createState() => _SwipeToSkipState();
}

class _SwipeToSkipState extends State<_SwipeToSkip> {
  double _dx = 0;
  static const _threshold = 70.0;

  void _end(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (_dx < -_threshold || velocity < -600) {
      widget.onNext();
    } else if (_dx > _threshold || velocity > 600) {
      widget.onPrevious();
    }
    setState(() => _dx = 0);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      onHorizontalDragUpdate: (d) =>
          setState(() => _dx = (_dx + d.delta.dx).clamp(-120.0, 120.0)),
      onHorizontalDragEnd: _end,
      onHorizontalDragCancel: () => setState(() => _dx = 0),
      child: AnimatedContainer(
        duration: Duration(milliseconds: _dx == 0 ? 180 : 0),
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(_dx, 0, 0),
        child: Opacity(
          opacity: (1 - _dx.abs() / 240).clamp(0.5, 1.0),
          child: widget.child,
        ),
      ),
    );
  }
}
