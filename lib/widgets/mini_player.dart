import 'package:flutter/material.dart';

import '../player/player_controller.dart';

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
        final color = controller.dominantColor;

        return GestureDetector(
          onTap: onTap,
          child: Container(
            margin: const EdgeInsets.all(8),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [color.withValues(alpha: 0.8), Colors.black87],
              ),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.3),
                  blurRadius: 10,
                  spreadRadius: 2,
                  offset: const Offset(0, 4),
                ),
              ],
              border: Border.all(color: Colors.white24, width: 0.5),
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: song.artUrl == null
                      ? Container(width: 45, height: 45, color: Colors.white10)
                      : Image.network(song.artUrl!,
                          width: 45, height: 45, fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                              width: 45, height: 45, color: Colors.white10)),
                ),
                const SizedBox(width: 12),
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
                              fontWeight: FontWeight.bold,
                              fontSize: 14)),
                      Text(song.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.7),
                              fontSize: 12)),
                    ],
                  ),
                ),
                StreamBuilder<bool>(
                  stream: controller.player.playingStream,
                  builder: (context, snapshot) {
                    final playing = snapshot.data ?? false;
                    return IconButton(
                      icon: Icon(
                          playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 28),
                      onPressed: playing
                          ? controller.player.pause
                          : controller.player.play,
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
