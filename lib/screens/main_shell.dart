import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../models/song.dart';
import '../player/player_controller.dart';
import '../services/desktop_window.dart';
import '../services/pc_link_manager.dart';
import '../services/update_service.dart';
import '../services/youtube_source.dart';
import '../widgets/ambient_background.dart';
import '../widgets/desktop_layout.dart';
import '../widgets/mini_player.dart';
import '../widgets/settings_sheet.dart';
import '../widgets/update_dialog.dart';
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
  final UpdateService _updates = UpdateService();
  final GlobalKey<SearchScreenState> _searchKey = GlobalKey<SearchScreenState>();
  // Menjaga isi tab saat pindah antara tata letak HP dan layar lebar.
  final GlobalKey _tabsKey = GlobalKey();

  PlayerController get _c => widget.controller;

  StreamSubscription<String>? _desktopMessages;
  StreamSubscription<String>? _linkMessages;

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 3)));
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkUpdate());
    // Hasil pasang/sinkron HP <-> PC (misalnya dari tautan QR).
    _linkMessages = PcLinkManager.instance.messages.stream.listen(_toast);
    if (YoutubeSource.isWindows) {
      _desktopMessages = DesktopWindow.instance.messages.stream.listen(_toast);
    }
  }

  @override
  void dispose() {
    _desktopMessages?.cancel();
    _linkMessages?.cancel();
    super.dispose();
  }

  Future<void> _checkUpdate() async {
    // Saat `flutter run` (debug) nomor build selalu 1, jadi popup update
    // akan selalu muncul. Cek otomatis hanya di APK rilis.
    if (kDebugMode) return;
    final update = await _updates.check();
    if (update != null && mounted) showUpdateDialog(context, update);
  }

  Future<void> _guard(Future<void> Function() action) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
    } catch (e) {
      messenger.showSnackBar(SnackBar(
        content: Text(e.toString()),
        backgroundColor: Colors.redAccent,
        duration: const Duration(seconds: 5),
      ));
    }
  }

  Future<void> _playSong(Song song) => _guard(() => _c.playSong(song));
  Future<void> _playAll(List<Song> songs) => _guard(() => _c.playList(songs, shuffle: true));

  void _showError(Object e) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(e.toString()),
      backgroundColor: Colors.redAccent,
      duration: const Duration(seconds: 5),
    ));
  }

  /// Dari kartu kategori di Beranda: pindah ke tab Cari lalu cari.
  void _browse(String query) {
    setState(() => _currentIndex = 1);
    _searchKey.currentState?.searchFor(query);
  }

  void _openFullPlayer() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FullPlayerScreen(controller: _c),
    );
  }

  void _openSettings() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: const Color(0xFF181818),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => SettingsSheet(controller: _c, updates: _updates),
    );
  }

  @override
  Widget build(BuildContext context) {
    // IndexedStack menjaga state tiap tab (hasil pencarian, scroll, dll).
    final tabs = IndexedStack(
      key: _tabsKey,
      index: _currentIndex,
      children: [
        HomeScreen(
          controller: _c,
          onPlaySong: _playSong,
          onPlayAll: _playAll,
          onBrowse: _browse,
          onOpenSettings: _openSettings,
        ),
        SearchScreen(key: _searchKey, controller: _c, onPlaySong: _playSong),
        LibraryScreen(controller: _c, onError: _showError),
      ],
    );
    final wide = YoutubeSource.isWindows &&
        MediaQuery.sizeOf(context).width >= desktopWideBreakpoint;
    return wide ? _buildWide(tabs) : _buildNarrow(tabs);
  }

  /// PC layar lebar: menu kiri, isi di tengah, baris pemutar di bawah.
  Widget _buildWide(Widget tabs) {
    return Scaffold(
      body: AmbientBackground(
        colors: _c.themeColors,
        reach: 0.55,
        child: Column(
          children: [
            Expanded(
              child: Row(
                children: [
                  DesktopSidebar(
                    index: _currentIndex,
                    onSelect: (i) => setState(() => _currentIndex = i),
                    onSettings: _openSettings,
                  ),
                  Expanded(child: tabs),
                ],
              ),
            ),
            DesktopPlayerBar(controller: _c, onOpenFull: _openFullPlayer),
          ],
        ),
      ),
    );
  }

  Widget _buildNarrow(Widget tabs) {
    return Scaffold(
      body: AmbientBackground(
        colors: _c.themeColors,
        reach: 0.55,
        child: Stack(
        children: [
          tabs,
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: MiniPlayer(controller: _c, onTap: _openFullPlayer),
          ),
        ],
      ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        backgroundColor: Colors.black.withValues(alpha: 0.92),
        selectedItemColor: context.accent,
        unselectedItemColor: Colors.white54,
        currentIndex: _currentIndex,
        onTap: (i) => setState(() => _currentIndex = i),
        type: BottomNavigationBarType.fixed,
        elevation: 0,
        selectedFontSize: 11,
        unselectedFontSize: 11,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home_outlined), activeIcon: Icon(Icons.home_rounded), label: 'Beranda'),
          BottomNavigationBarItem(icon: Icon(Icons.search_rounded), label: 'Cari'),
          BottomNavigationBarItem(icon: Icon(Icons.library_music_outlined), activeIcon: Icon(Icons.library_music_rounded), label: 'Koleksi'),
        ],
      ),
    );
  }
}
