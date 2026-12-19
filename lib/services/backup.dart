import 'dart:convert';

import '../models/play_entry.dart';
import '../models/song.dart';
import 'listening_stats.dart';
import 'year_stats.dart';

/// Isi koleksi pengguna yang bisa dicadangkan ke satu file JSON.
class LibraryData {
  const LibraryData({
    required this.favorites,
    required this.playlists,
    required this.history,
    required this.playLog,
    required this.years,
    this.followed = const [],
  });

  final List<Song> favorites;
  final Map<String, List<Song>> playlists;
  final List<PlayEntry> history;
  final List<PlayEvent> playLog;
  final Map<int, YearStats> years;

  /// Artis yang diikuti: {name, url?, art?}.
  final List<Map<String, dynamic>> followed;

  static const _app = 'ArchiveMusic';
  static const _version = 1;

  String encode() => jsonEncode({
        'app': _app,
        'version': _version,
        'createdAt': DateTime.now().toIso8601String(),
        'favorites': favorites.map((s) => s.toJson()).toList(),
        'playlists': playlists
            .map((name, songs) => MapEntry(name, songs.map((s) => s.toJson()).toList())),
        'history': history.map((e) => e.toJson()).toList(),
        'playLog': playLog.map((e) => e.toJson()).toList(),
        'years': YearStats.encodeAll(years),
        'followed': followed,
      });

  /// Melempar [FormatException] kalau bukan file cadangan ArchiveMusic.
  factory LibraryData.decode(String text) {
    const invalid = FormatException('Ini bukan file cadangan ArchiveMusic.');
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      throw invalid;
    }
    if (json is! Map || json['app'] != _app) throw invalid;
    if ((json['version'] as num? ?? 0) > _version) {
      throw const FormatException(
          'Cadangan ini dibuat oleh versi aplikasi yang lebih baru. Update dulu aplikasinya.');
    }
    Map<String, dynamic> map(Object? v) => Map<String, dynamic>.from(v as Map);
    List<Song> songs(Object? v) =>
        (v as List? ?? const []).map((e) => Song.fromJson(map(e))).toList();
    try {
      return LibraryData(
        favorites: songs(json['favorites']),
        playlists: map(json['playlists'] ?? const {})
            .map((name, list) => MapEntry(name, songs(list))),
        history: (json['history'] as List? ?? const [])
            .map((e) => PlayEntry.fromJson(map(e)))
            .toList(),
        playLog: (json['playLog'] as List? ?? const [])
            .map((e) => PlayEvent.fromJson(map(e)))
            .toList(),
        years: YearStats.decodeAll(map(json['years'] ?? const {})),
        followed: (json['followed'] as List? ?? const [])
            .map((e) => map(e))
            .where((m) => m['name'] is String)
            .toList(),
      );
    } on TypeError {
      throw const FormatException('File cadangan rusak atau tidak lengkap.');
    }
  }

  /// Tanpa lagu dari file di PC (tidak bisa diputar di perangkat lain).
  /// Dipakai saat sinkron HP <-> PC.
  LibraryData withoutLocalSongs() {
    List<Song> keep(List<Song> songs) => songs.where((s) => !s.isLocal).toList();
    return LibraryData(
      favorites: keep(favorites),
      playlists: playlists.map((name, songs) => MapEntry(name, keep(songs))),
      history: history.where((e) => !e.song.isLocal).toList(),
      playLog: playLog,
      years: years,
      followed: followed,
    );
  }

  /// Gabungkan cadangan ke koleksi sekarang. Tidak ada yang dihapus, dan
  /// memulihkan file yang sama dua kali tidak menggandakan apa pun.
  LibraryData merge(LibraryData other) {
    final merged = {for (final e in playlists.entries) e.key: List<Song>.of(e.value)};
    other.playlists.forEach((name, songs) {
      final list = merged.putIfAbsent(name, () => []);
      final known = list.toSet();
      list.addAll(songs.where(known.add));
    });

    final entries = {for (final e in history) e.song.key: e};
    for (final e in other.history) {
      final mine = entries[e.song.key];
      entries[e.song.key] = mine == null
          ? e
          : PlayEntry(
              song: mine.song,
              count: mine.count > e.count ? mine.count : e.count,
              lastPlayed: mine.lastPlayed.isAfter(e.lastPlayed) ? mine.lastPlayed : e.lastPlayed,
            );
    }

    final seen = <String>{};
    final log = [...playLog, ...other.playLog]
        .where((e) => seen.add('${e.key}@${e.time.millisecondsSinceEpoch ~/ 1000}'))
        .toList()
      ..sort((a, b) => a.time.compareTo(b.time));

    final allYears = Map.of(years);
    other.years.forEach((year, stats) {
      final mine = allYears[year];
      if (mine == null || stats.plays > mine.plays) allYears[year] = stats;
    });

    final artists = {for (final a in followed) (a['name'] as String).toLowerCase(): a};
    for (final a in other.followed) {
      artists.putIfAbsent((a['name'] as String).toLowerCase(), () => a);
    }

    return LibraryData(
      favorites: {...favorites, ...other.favorites}.toList(),
      playlists: merged,
      history: entries.values.toList()
        ..sort((a, b) => b.lastPlayed.compareTo(a.lastPlayed)),
      playLog: log,
      years: allYears,
      followed: artists.values.toList(),
    );
  }
}
