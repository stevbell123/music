import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../models/song.dart';
import '../player/player_controller.dart';
import '../widgets/song_tile.dart';

class LikedSongsScreen extends StatelessWidget {
  final PlayerController controller;
  final ValueChanged<Song> onPlaySong;
  const LikedSongsScreen({super.key, required this.controller, required this.onPlaySong});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0),
      // Mendengarkan controller, jadi daftar langsung ter-update saat
      // lagu dihapus atau ditambah.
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
                          : () => onPlaySong((List<Song>.from(songs)..shuffle()).first),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: songs.isEmpty ? null : () => onPlaySong(songs.first),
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
                        padding: const EdgeInsets.only(bottom: 24),
                        itemCount: songs.length,
                        itemBuilder: (context, i) {
                          final song = songs[i];
                          return SongTile(
                            song: song,
                            controller: controller,
                            onTap: () => onPlaySong(song),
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
