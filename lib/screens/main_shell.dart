import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../player/player_controller.dart';
import '../widgets/mini_player.dart';
import 'full_player_screen.dart';
import 'home_screen.dart';
import 'library_screen.dart';
import 'search_screen.dart';

/// Kerangka utama: tab bawah + mini player.
class MainShell extends StatefulWidget {
  final PlayerController controller;
  const MainShell({super.key, required this.controller});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = 0;

  PlayerController get _c => widget.controller;

  Future<void> _play(String query) async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(const SnackBar(
      content: Text('Memproses dari server...'),
      backgroundColor: archiveAccentColor,
      duration: Duration(seconds: 2),
    ));
    try {
      await _c.playQuery(query);
    } catch (e) {
      messenger.showSnackBar(SnackBar(
        content: Text(e.toString()),
        backgroundColor: Colors.redAccent,
        duration: const Duration(seconds: 5),
      ));
    }
  }

  void _openFullPlayer() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FullPlayerScreen(controller: _c),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // IndexedStack menjaga state tiap tab (teks pencarian, scroll, dll).
          IndexedStack(
            index: _currentIndex,
            children: [
              HomeScreen(onPlay: _play),
              SearchScreen(controller: _c, onPlay: _play),
              LibraryScreen(controller: _c, onPlay: _play),
            ],
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: MiniPlayer(controller: _c, onTap: _openFullPlayer),
          ),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        backgroundColor: Colors.black,
        selectedItemColor: archiveAccentColor,
        unselectedItemColor: Colors.white54,
        currentIndex: _currentIndex,
        onTap: (i) => setState(() => _currentIndex = i),
        type: BottomNavigationBarType.fixed,
        elevation: 10,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home_filled), label: 'Beranda'),
          BottomNavigationBarItem(icon: Icon(Icons.search_rounded), label: 'Cari'),
          BottomNavigationBarItem(icon: Icon(Icons.library_music), label: 'Koleksi'),
        ],
      ),
    );
  }
}
