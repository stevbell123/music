import 'dart:math';

import '../models/play_entry.dart';
import '../models/song.dart';
import 'library_storage.dart';
import 'youtube_source.dart';

/// Rekomendasi sederhana tapi efektif, semuanya di HP:
/// 1. Ambil artis yang paling sering kamu dengar (bobot: jumlah putar,
///    lagu yang baru diputar dapat bobot lebih).
/// 2. Cari lagu-lagu artis itu di YouTube Music.
/// 3. Buang lagu yang sudah sering kamu putar, lalu campur.
///
/// Hasil disimpan sehari supaya tidak boros kuota; dibuat ulang kalau
/// hari berganti atau artis favoritmu berubah.
class RecommendationService {
  RecommendationService(this._source, this._storage);

  final YoutubeSource _source;
  final LibraryStorage _storage;

  /// Untuk pengguna baru yang belum punya riwayat.
  static const starterQueries = [
    'lagu hits indonesia terbaru',
    'top global hits',
  ];

  static List<String> topArtists(List<PlayEntry> history, {int limit = 3}) {
    final now = DateTime.now();
    final scores = <String, double>{};
    for (final e in history) {
      final artist = e.song.artist;
      if (artist.isEmpty || artist == 'Unknown') continue;
      final days = now.difference(e.lastPlayed).inDays;
      final recency = days <= 3 ? 1.5 : (days <= 14 ? 1.0 : 0.5);
      scores[artist] = (scores[artist] ?? 0) + e.count * recency;
    }
    final sorted = scores.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return sorted.take(limit).map((e) => e.key).toList();
  }

  Future<List<Song>> recommend(List<PlayEntry> history,
      {bool forceRefresh = false}) async {
    final artists = topArtists(history);
    final queries = artists.isEmpty ? starterQueries : artists;
    final signature = queries.join('|');
    final today = DateTime.now().toIso8601String().substring(0, 10);

    if (!forceRefresh) {
      final cache = await _storage.loadRecoCache();
      if (cache != null &&
          cache['signature'] == signature &&
          cache['day'] == today) {
        return (cache['songs'] as List)
            .map((e) => Song.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
    }

    // Lagu yang sudah diputar 2x atau lebih tidak perlu direkomendasikan.
    final known = history.where((e) => e.count >= 2).map((e) => e.song.key).toSet();

    final perQuery = <List<Song>>[];
    for (final q in queries) {
      try {
        final results = await _source.search(q);
        perQuery.add(results
            .where((s) => !known.contains(s.key))
            .take(artists.isEmpty ? 10 : 7)
            .toList());
      } catch (_) {
        perQuery.add(const []);
      }
    }

    // Selang-seling antar artis supaya tidak menumpuk satu artis.
    final mixed = <Song>[];
    final seen = <String>{};
    for (var i = 0; perQuery.any((l) => i < l.length); i++) {
      for (final list in perQuery) {
        if (i < list.length && seen.add(list[i].key)) mixed.add(list[i]);
      }
    }
    // Sedikit acak di dalam blok kecil, supaya terasa segar tiap hari.
    final rnd = Random(today.hashCode);
    for (var i = 0; i + 3 <= mixed.length; i += 3) {
      final block = mixed.sublist(i, i + 3)..shuffle(rnd);
      mixed.setRange(i, i + 3, block);
    }
    final result = mixed.take(18).toList();

    if (result.isNotEmpty) {
      await _storage.saveRecoCache({
        'signature': signature,
        'day': today,
        'songs': result.map((s) => s.toJson()).toList(),
      });
    }
    return result;
  }
}
