import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../models/song.dart';
import '../player/player_controller.dart';
import '../services/library_storage.dart';
import 'liked_songs_screen.dart';

class LibraryScreen extends StatefulWidget {
  final PlayerController controller;
  final ValueChanged<Song> onPlaySong;
  const LibraryScreen({super.key, required this.controller, required this.onPlaySong});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final LibraryStorage _storage = LibraryStorage();
  final TextEditingController _playlistName = TextEditingController();
  Map<String, List<String>> _playlists = {};
  String _activeChip = "Playlist";

  @override
  void initState() {
    super.initState();
    _loadPlaylists();
  }

  @override
  void dispose() {
    _playlistName.dispose();
    super.dispose();
  }

  Future<void> _loadPlaylists() async {
    final data = await _storage.loadPlaylists();
    if (mounted) setState(() => _playlists = data);
  }

  Future<void> _createPlaylist(String name) async {
    name = name.trim();
    if (name.isEmpty || _playlists.containsKey(name)) return;
    setState(() => _playlists[name] = []);
    await _storage.savePlaylists(_playlists);
  }

  void _showCreateDialog() {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF282828),
        title: const Text("Nama Playlist", style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: _playlistName,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
              hintText: "Nama...", hintStyle: TextStyle(color: Colors.white30)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text("Batal", style: TextStyle(color: Colors.white70)),
          ),
          TextButton(
            onPressed: () {
              _createPlaylist(_playlistName.text);
              _playlistName.clear();
              Navigator.pop(dialogContext);
            },
            child: const Text("Buat", style: TextStyle(color: archiveAccentColor)),
          ),
        ],
      ),
    );
  }

  void _comingSoon(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(text), duration: const Duration(seconds: 1)));
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 18,
                  backgroundColor: archiveAccentColor,
                  child: Text("AM",
                      style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 14)),
                ),
                const SizedBox(width: 12),
                const Text("Koleksi Kamu",
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white)),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.add, color: Colors.white, size: 28),
                  onPressed: _showCreateDialog,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                _chip("Playlist"),
                const SizedBox(width: 10),
                _chip("Album"),
                const SizedBox(width: 10),
                _chip("Artis"),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                GestureDetector(
                  onTap: () => _comingSoon("Fitur mengurutkan segera hadir!"),
                  child: const Row(
                    children: [
                      Icon(Icons.swap_vert_rounded, color: Colors.white70, size: 20),
                      SizedBox(width: 8),
                      Text("Terakhir", style: TextStyle(color: Colors.white70, fontSize: 14)),
                    ],
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () => _comingSoon("Tampilan Grid segera hadir!"),
                  child: const Icon(Icons.grid_view_rounded, color: Colors.white70, size: 20),
                ),
              ],
            ),
          ),
          Expanded(child: _buildContent()),
        ],
      ),
    );
  }

  Widget _buildContent() {
    if (_activeChip == "Album") {
      return const Center(
          child: Text("Belum ada album yang disimpan.",
              style: TextStyle(color: Colors.white54, fontSize: 16)));
    }
    if (_activeChip == "Artis") {
      return const Center(
          child: Text("Belum ada artis yang diikuti.",
              style: TextStyle(color: Colors.white54, fontSize: 16)));
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 90),
      children: [
        ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) => ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            leading: Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [archiveAccentColor, Colors.blueAccent],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.favorite, color: Colors.white, size: 28),
            ),
            title: const Text("Lagu yang Disukai",
                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500)),
            subtitle: Row(
              children: [
                const Icon(Icons.push_pin, color: archiveAccentColor, size: 14),
                const SizedBox(width: 4),
                Text("Playlist • ${widget.controller.favorites.length} lagu",
                    style: const TextStyle(color: Colors.white70, fontSize: 13)),
              ],
            ),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => LikedSongsScreen(
                    controller: widget.controller, onPlaySong: widget.onPlaySong),
              ),
            ),
          ),
        ),
        if (_playlists.isEmpty)
          const Padding(
            padding: EdgeInsets.all(20),
            child: Center(
                child: Text("Belum ada playlist buatanmu.",
                    style: TextStyle(color: Colors.white30))),
          )
        else
          ..._playlists.keys.map((name) => ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                leading: Container(
                  width: 60,
                  height: 60,
                  color: Colors.grey[850],
                  child: const Icon(Icons.music_note, color: Colors.white54, size: 30),
                ),
                title: Text(name,
                    style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500)),
                subtitle: const Text("Playlist • ArchiveMusic",
                    style: TextStyle(color: Colors.white70, fontSize: 13)),
              )),
      ],
    );
  }

  Widget _chip(String label) {
    final active = _activeChip == label;
    return GestureDetector(
      onTap: () => setState(() => _activeChip = label),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: active ? archiveAccentColor : Colors.transparent,
          border: Border.all(color: active ? archiveAccentColor : Colors.white30),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(label,
            style: TextStyle(
              color: active ? Colors.black : Colors.white,
              fontSize: 13,
              fontWeight: active ? FontWeight.bold : FontWeight.normal,
            )),
      ),
    );
  }
}
