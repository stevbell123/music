import 'dart:math';

import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';

class HomeScreen extends StatefulWidget {
  final ValueChanged<String> onPlay;
  const HomeScreen({super.key, required this.onPlay});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // Sementara masih daftar tetap. Akan diganti beranda dinamis (langkah 4).
  static const List<Map<String, String>> _songPool = [
    {"title": "Ariana Grande - bye (Altare Remix)", "query": "Ariana Grande bye Altare Remix"},
    {"title": "Alan Walker - Spectre", "query": "Alan Walker Spectre NCS"},
    {"title": "Coldplay - Yellow", "query": "Coldplay Yellow audio"},
    {"title": "Maroon 5 - Sugar", "query": "Maroon 5 Sugar audio"},
    {"title": "Imagine Dragons - Believer", "query": "Imagine Dragons Believer audio"},
    {"title": "Blackpink - How You Like That", "query": "Blackpink How You Like That audio"},
  ];

  List<Map<String, String>> _daily = [];

  @override
  void initState() {
    super.initState();
    _generateDailyMix();
  }

  void _generateDailyMix() {
    final list = List<Map<String, String>>.from(_songPool)..shuffle(Random());
    setState(() => _daily = list.take(4).toList());
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.graphic_eq_rounded, color: archiveAccentColor, size: 28),
                    SizedBox(width: 8),
                    Text("Archive", style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white)),
                    Text("Music", style: TextStyle(fontSize: 24, fontWeight: FontWeight.w300, color: archiveAccentColor)),
                  ],
                ),
                IconButton(
                  icon: const Icon(Icons.refresh_rounded, color: Colors.white70),
                  onPressed: _generateDailyMix,
                ),
              ],
            ),
            const SizedBox(height: 25),
            const Text("Rekomendasi Untukmu Hari Ini:",
                style: TextStyle(fontSize: 16, color: Colors.white70, fontWeight: FontWeight.w500)),
            const SizedBox(height: 10),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.only(bottom: 90),
                itemCount: _daily.length,
                itemBuilder: (context, i) {
                  final song = _daily[i];
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(vertical: 4),
                    leading: const Icon(Icons.play_circle_fill_rounded, color: archiveAccentColor, size: 40),
                    title: Text(song["title"]!,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500)),
                    subtitle: const Text("Ketuk untuk memutar",
                        style: TextStyle(color: Colors.white30, fontSize: 12)),
                    onTap: () => widget.onPlay(song["query"]!),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
