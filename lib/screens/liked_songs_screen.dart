import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../models/song.dart';
import '../player/player_controller.dart';
import '../services/metadata_service.dart';

class LikedSongsScreen extends StatelessWidget {
  final PlayerController controller;
  final ValueChanged<String> onPlay;
  const LikedSongsScreen({super.key, required this.controller, required this.onPlay});

  void _play(BuildContext context, Song song) {
    onPlay(song.query);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0),
      // Mendengarkan controller, jadi daftar langsung ter-update
      // saat lagu dihapus (dulu harus pushReplacement dan tetap basi).
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final songs = controller.favorites;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Text("Lagu yang Disukai",
                    style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.white)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: Row(
                  children: [
                    Text("${songs.length} lagu",
                        style: const TextStyle(color: Colors.white54, fontSize: 14)),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Putar acak',
                      icon: const Icon(Icons.shuffle, color: archiveAccentColor, size: 28),
                      onPressed: songs.isEmpty
                          ? null
                          : () {
                              final shuffled = List<Song>.from(songs)..shuffle();
                              _play(context, shuffled.first);
                            },
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: songs.isEmpty ? null : () => _play(context, songs.first),
                      child: Container(
                        height: 50,
                        width: 50,
                        decoration: const BoxDecoration(
                            shape: BoxShape.circle, color: archiveAccentColor),
                        child: const Icon(Icons.play_arrow, color: Colors.black, size: 32),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: songs.isEmpty
                    ? const Center(
                        child: Text("Belum ada lagu favorit.",
                            style: TextStyle(color: Colors.white54)))
                    : ListView.builder(
                        itemCount: songs.length,
                        itemBuilder: (context, i) {
                          final song = songs[i];
                          return ListTile(
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                            leading: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: Image.network(
                                song.artUrl ?? placeholderArt(song.title),
                                width: 50,
                                height: 50,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(
                                    width: 50, height: 50, color: Colors.white10),
                              ),
                            ),
                            title: Text(song.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w500)),
                            subtitle: Text(song.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white54, fontSize: 13)),
                            onTap: () => _play(context, song),
                            trailing: IconButton(
                              icon: const Icon(Icons.favorite, color: archiveAccentColor),
                              onPressed: () {
                                controller.removeFavorite(song);
                                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                                    content: Text("Dihapus dari favorit"),
                                    duration: Duration(seconds: 1)));
                              },
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
