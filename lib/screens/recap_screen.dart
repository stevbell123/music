import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../player/player_controller.dart';
import '../services/listening_stats.dart';
import '../widgets/cover_image.dart';
import '../widgets/share_card.dart';

/// Rekap ala "Wrapped": minggu ini dan per tahun. Kartunya bisa
/// dibagikan sebagai gambar (mis. ke story Instagram/WhatsApp).
class RecapScreen extends StatefulWidget {
  final PlayerController controller;
  const RecapScreen({super.key, required this.controller});

  @override
  State<RecapScreen> createState() => _RecapScreenState();
}

class _RecapScreenState extends State<RecapScreen> {
  final GlobalKey _cardKey = GlobalKey();
  late final List<Recap> _recaps = [
    widget.controller.stats.weeklyRecap(),
    ...widget.controller.yearRecaps,
  ];
  int _selected = 0;
  Recap get _recap => _recaps[_selected];
  bool _sharing = false;

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'
  ];
  String _date(DateTime d) => '${d.day} ${_months[d.month - 1]}';

  Future<void> _share() async {
    setState(() => _sharing = true);
    await shareAsImage(context, _cardKey,
        fileName: 'rekap-archivemusic.png',
        text: 'Rekap ArchiveMusic-ku: ${_recap.period.toLowerCase()} 🎧');
    if (mounted) setState(() => _sharing = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: const Text('Rekap'),
      ),
      body: Column(
        children: [
          if (_recaps.length > 1)
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  for (final (i, r) in _recaps.indexed)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(r.period),
                        selected: i == _selected,
                        showCheckmark: false,
                        selectedColor: archiveAccentColor,
                        backgroundColor: Colors.white10,
                        side: BorderSide.none,
                        labelStyle: TextStyle(
                            color: i == _selected ? Colors.black : Colors.white,
                            fontWeight: FontWeight.w600),
                        onSelected: (_) => setState(() => _selected = i),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(child: _body()),
        ],
      ),
    );
  }

  Widget _body() {
    return _recap.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                    'Belum ada lagu yang diputar minggu ini.\nDengarkan beberapa lagu dulu, '
                    'lalu kembali ke sini ✨',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white54, height: 1.5)),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                RepaintBoundary(key: _cardKey, child: _card()),
                const SizedBox(height: 20),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: archiveAccentColor,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: _sharing ? null : _share,
                  icon: const Icon(Icons.ios_share_rounded),
                  label: const Text('Bagikan / simpan gambar',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            );
  }

  Widget _card() {
    final r = _recap;
    return AspectRatio(
      aspectRatio: 9 / 16,
      child: Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(
            colors: [Color(0xFF00363D), Color(0xFF0A0A0A), Color(0xFF1A0B2E)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const BrandMark(),
                const Spacer(),
                Text('${_date(r.from)} – ${_date(r.to)}',
                    style: const TextStyle(color: Colors.white54, fontSize: 12)),
              ],
            ),
            const SizedBox(height: 18),
            Text('${r.period} kamu mendengarkan',
                style: const TextStyle(color: Colors.white70, fontSize: 14)),
            Text('${r.totalMinutes} menit',
                style: const TextStyle(
                    color: Colors.white, fontSize: 40, fontWeight: FontWeight.w900, height: 1.1)),
            Text(
                [
                  '${r.totalPlays} kali putar',
                  '${r.uniqueSongs} lagu berbeda',
                  if (r.busiestMonth != null) 'paling ramai ${_months[r.busiestMonth! - 1]}',
                ].join(' · '),
                style: const TextStyle(color: Colors.white54, fontSize: 12)),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: archiveAccentColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(30),
              ),
              child: Text(
                  '${r.personaEmoji} ${r.persona} · paling sering jam ${r.peakHour.toString().padLeft(2, '0')}.00',
                  style: const TextStyle(color: archiveAccentColor, fontWeight: FontWeight.bold, fontSize: 12)),
            ),
            const SizedBox(height: 18),
            const Text('LAGU TERATAS',
                style: TextStyle(color: Colors.white38, fontSize: 11, letterSpacing: 1.5)),
            const SizedBox(height: 8),
            ...r.topSongs.asMap().entries.map((e) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 22,
                        child: Text('${e.key + 1}',
                            style: TextStyle(
                                color: e.key == 0 ? archiveAccentColor : Colors.white54,
                                fontWeight: FontWeight.bold)),
                      ),
                      CoverImage(
                          url: e.value.song.artUrl,
                          fallbackTitle: e.value.song.title,
                          size: 36,
                          radius: 4),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(e.value.song.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
                            Text(e.value.song.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white54, fontSize: 11)),
                          ],
                        ),
                      ),
                      Text('${e.value.plays}x',
                          style: const TextStyle(color: Colors.white38, fontSize: 11)),
                    ],
                  ),
                )),
            const Spacer(),
            if (r.topArtists.isNotEmpty) ...[
              const Text('ARTIS FAVORIT',
                  style: TextStyle(color: Colors.white38, fontSize: 11, letterSpacing: 1.5)),
              const SizedBox(height: 6),
              Text(r.topArtists.map((a) => a.name).join('  ·  '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
            ],
            const SizedBox(height: 10),
            const Text('Dengar tanpa jeda.',
                style: TextStyle(color: Colors.white24, fontSize: 11, letterSpacing: 1)),
          ],
        ),
      ),
    );
  }
}
