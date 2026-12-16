import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../models/song.dart';
import '../player/player_controller.dart';
import '../services/listening_stats.dart';
import '../widgets/home_widgets.dart';
import '../widgets/mood_card.dart';
import 'recap_screen.dart';

class HomeScreen extends StatefulWidget {
  final PlayerController controller;
  final ValueChanged<Song> onPlaySong;
  final ValueChanged<List<Song>> onPlayAll;
  final ValueChanged<String> onBrowse;
  final VoidCallback onOpenSettings;
  const HomeScreen({
    super.key,
    required this.controller,
    required this.onPlaySong,
    required this.onPlayAll,
    required this.onBrowse,
    required this.onOpenSettings,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  PlayerController get _c => widget.controller;
  TimeCapsule? _capsule;

  @override
  void initState() {
    super.initState();
    _c.loadRecommendations();
    _c.loadMood();
    // Dihitung sekali saat dibuka (bukan tiap rebuild) supaya ringan.
    _capsule = _c.stats.timeCapsule();
  }

  Future<void> _refresh() async {
    setState(() => _capsule = _c.stats.timeCapsule());
    await Future.wait([
      _c.loadRecommendations(force: true),
      _c.loadMood(force: true),
    ]);
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 11) return 'Selamat pagi';
    if (h < 15) return 'Selamat siang';
    if (h < 18) return 'Selamat sore';
    return 'Selamat malam';
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListenableBuilder(
        listenable: _c,
        builder: (context, _) {
          final recent = _c.recentSongs(limit: 6);
          final top = _c.topSongs();
          final artists = _c.topArtists;
          final reco = _c.recommendations;

          return RefreshIndicator(
            color: archiveAccentColor,
            backgroundColor: const Color(0xFF1E1E1E),
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.only(bottom: 100),
              children: [
                _buildHeader(),

                // Baru diputar: grid 2 kolom
                if (recent.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        mainAxisExtent: 52,
                      ),
                      itemCount: recent.length,
                      itemBuilder: (context, i) => QuickTile(
                        song: recent[i],
                        controller: _c,
                        onTap: () => widget.onPlaySong(recent[i]),
                      ),
                    ),
                  ),

                // Mood sesuai jam
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                  child: MoodCard(
                    mood: _c.mood,
                    loading: _c.moodLoading,
                    onPlay: _c.moodSongs.isEmpty ? null : () => widget.onPlayAll(_c.moodSongs),
                  ),
                ),
                if (_c.moodSongs.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: SongCarousel(
                        songs: _c.moodSongs, controller: _c, onPlaySong: widget.onPlaySong),
                  ),

                // Kapsul Waktu
                if (_capsule != null) ...[
                  SectionHeader(
                    title: '🕰️ Kapsul Waktu · ${_capsule!.title}',
                    subtitle: _capsule!.subtitle,
                    action: IconButton(
                      tooltip: 'Putar semua',
                      icon: const Icon(Icons.play_circle_fill_rounded,
                          color: archiveAccentColor, size: 32),
                      onPressed: () => widget.onPlayAll(_capsule!.songs),
                    ),
                  ),
                  SongCarousel(
                      songs: _capsule!.songs, controller: _c, onPlaySong: widget.onPlaySong),
                ],

                // Rekomendasi
                SectionHeader(
                  title: _c.hasHistory ? 'Rekomendasi untukmu' : 'Mulai dari sini',
                  subtitle: artists.isNotEmpty
                      ? 'Karena kamu sering dengar ${artists.join(", ")}'
                      : 'Lagu populer saat ini',
                  action: IconButton(
                    tooltip: 'Muat ulang',
                    icon: const Icon(Icons.refresh_rounded, color: Colors.white54),
                    onPressed:
                        _c.recoLoading ? null : () => _c.loadRecommendations(force: true),
                  ),
                ),
                if (_c.recoLoading && reco.isEmpty)
                  const CarouselSkeleton()
                else if (reco.isEmpty)
                  _emptyReco()
                else
                  SongCarousel(songs: reco, controller: _c, onPlaySong: widget.onPlaySong),

                // Sering didengar
                if (top.isNotEmpty) ...[
                  const SectionHeader(
                      title: 'Sering kamu dengar', subtitle: 'Lagu yang paling sering kamu putar'),
                  SongCarousel(songs: top, controller: _c, onPlaySong: widget.onPlaySong),
                ],

                // Rekap mingguan
                if (_c.hasHistory)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
                    child: RecapTeaser(
                      onTap: () => Navigator.push(context,
                          MaterialPageRoute(builder: (_) => RecapScreen(controller: _c))),
                    ),
                  ),

                // Jelajahi
                const SectionHeader(title: 'Jelajahi', subtitle: 'Pilih suasana hatimu'),
                GenreGrid(onSelect: widget.onBrowse, limit: 6),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [archiveAccentColor, Colors.blueAccent.shade400],
              ),
            ),
            child: const Icon(Icons.graphic_eq_rounded, color: Colors.black, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(_greeting(),
                style: const TextStyle(
                    fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white)),
          ),
          IconButton(
            tooltip: 'Pengaturan',
            icon: const Icon(Icons.settings_outlined, color: Colors.white70),
            onPressed: widget.onOpenSettings,
          ),
        ],
      ),
    );
  }

  Widget _emptyReco() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Row(
        children: [
          Icon(Icons.wifi_off_rounded, color: Colors.white38),
          SizedBox(width: 12),
          Expanded(
            child: Text('Rekomendasi belum bisa dimuat. Tarik ke bawah untuk coba lagi.',
                style: TextStyle(color: Colors.white54, fontSize: 13)),
          ),
        ],
      ),
    );
  }
}
