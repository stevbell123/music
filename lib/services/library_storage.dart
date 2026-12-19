import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/equalizer_settings.dart';
import '../models/play_entry.dart';
import '../models/song.dart';
import 'youtube_source.dart';

/// Penyimpanan lokal: favorit, playlist, riwayat putar, pengaturan.
class LibraryStorage {
  static const _favoritesKey = 'favorite_songs_v2';
  static const _legacyFavoritesKey = 'liked_songs';
  static const _playlistsKey = 'custom_playlists';
  static const _qualityKey = 'audio_quality';
  static const _historyKey = 'play_history_v1';
  static const _searchHistoryKey = 'search_history_v1';
  static const _recoCacheKey = 'reco_cache_v1';
  static const _playlistsV2Key = 'playlists_v2';
  static const _playLogKey = 'play_log_v1';
  static const _moodCacheKey = 'mood_cache_v1';

  /// Batas riwayat & log supaya penyimpanan tetap kecil.
  static const maxHistory = 500;
  static const maxPlayLog = 4000;

  Future<List<Song>> loadFavorites() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_favoritesKey);
    if (raw != null) {
      final list = jsonDecode(raw) as List;
      return list
          .map((e) => Song.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }

    // Migrasi dari format lama (list judul saja).
    final legacy = prefs.getStringList(_legacyFavoritesKey);
    if (legacy != null && legacy.isNotEmpty) {
      final migrated = legacy.map(Song.fromLegacyTitle).toList();
      await saveFavorites(migrated);
      return migrated;
    }
    return [];
  }

  Future<void> saveFavorites(List<Song> songs) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _favoritesKey, jsonEncode(songs.map((s) => s.toJson()).toList()));
  }

  /// Playlist: nama -> daftar lagu (urutan dipertahankan).
  /// Data lama (nama -> list judul) otomatis dimigrasi.
  Future<Map<String, List<Song>>> loadPlaylists() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_playlistsV2Key);
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        return decoded.map((name, songs) => MapEntry(
            name,
            (songs as List)
                .map((e) => Song.fromJson(Map<String, dynamic>.from(e)))
                .toList()));
      } catch (_) {
        return {};
      }
    }
    final legacy = prefs.getString(_playlistsKey);
    if (legacy == null) return {};
    try {
      final decoded = jsonDecode(legacy) as Map<String, dynamic>;
      final migrated = decoded.map((name, titles) => MapEntry(
          name, List<String>.from(titles).map(Song.fromLegacyTitle).toList()));
      await savePlaylists(migrated);
      return migrated;
    } catch (_) {
      return {};
    }
  }

  Future<void> savePlaylists(Map<String, List<Song>> playlists) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _playlistsV2Key,
        jsonEncode(playlists.map(
            (name, songs) => MapEntry(name, songs.map((s) => s.toJson()).toList()))));
  }

  /// Log putar ringkas untuk Kapsul Waktu & Rekap Mingguan:
  /// setiap item {k: kunci lagu, t: detik epoch, d: durasi detik}.
  Future<List<Map<String, dynamic>>> loadPlayLog() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_playLogKey);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> savePlayLog(List<Map<String, dynamic>> log) async {
    final prefs = await SharedPreferences.getInstance();
    final start = log.length > maxPlayLog ? log.length - maxPlayLog : 0;
    await prefs.setString(_playLogKey, jsonEncode(log.sublist(start)));
  }

  /// Cache lagu per mood: {moodId: {day, songs}}.
  Future<Map<String, dynamic>> loadMoodCache() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_moodCacheKey);
    if (raw == null) return {};
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return {};
    }
  }

  Future<void> saveMoodCache(Map<String, dynamic> cache) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_moodCacheKey, jsonEncode(cache));
  }

  Future<AudioQuality> loadQuality() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString(_qualityKey);
    return AudioQuality.values.firstWhere(
      (q) => q.name == name,
      orElse: () => AudioQuality.auto,
    );
  }

  Future<void> saveQuality(AudioQuality quality) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_qualityKey, quality.name);
  }

  Future<List<PlayEntry>> loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_historyKey);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => PlayEntry.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveHistory(List<PlayEntry> entries) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmed = entries.take(maxHistory).map((e) => e.toJson()).toList();
    await prefs.setString(_historyKey, jsonEncode(trimmed));
  }

  Future<List<String>> loadSearchHistory() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_searchHistoryKey) ?? [];
  }

  Future<void> saveSearchHistory(List<String> queries) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_searchHistoryKey, queries.take(10).toList());
  }

  /// Cache rekomendasi: {signature, day, songs}.
  Future<Map<String, dynamic>?> loadRecoCache() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_recoCacheKey);
    if (raw == null) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveRecoCache(Map<String, dynamic> cache) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_recoCacheKey, jsonEncode(cache));
  }

  // Pengaturan kecil.
  Future<bool> loadRadio() async =>
      (await SharedPreferences.getInstance()).getBool('radio_enabled') ?? true;

  Future<void> saveRadio(bool enabled) async =>
      (await SharedPreferences.getInstance()).setBool('radio_enabled', enabled);

  Future<int> loadQuizBest() async =>
      (await SharedPreferences.getInstance()).getInt('quiz_best') ?? 0;

  Future<void> saveQuizBest(int score) async =>
      (await SharedPreferences.getInstance()).setInt('quiz_best', score);

  /// Pengaturan sakelar sederhana (lewati hening, ratakan volume, dll).
  Future<bool> loadFlag(String key, {required bool fallback}) async =>
      (await SharedPreferences.getInstance()).getBool(key) ?? fallback;

  Future<void> saveFlag(String key, bool value) async =>
      (await SharedPreferences.getInstance()).setBool(key, value);

  Future<String?> loadText(String key) async =>
      (await SharedPreferences.getInstance()).getString(key);

  Future<void> saveText(String key, String value) async =>
      (await SharedPreferences.getInstance()).setString(key, value);

  Future<EqualizerSettings> loadEqualizer() async {
    final raw = (await SharedPreferences.getInstance()).getString('equalizer_v1');
    if (raw == null) return const EqualizerSettings();
    try {
      return EqualizerSettings.fromJson(Map<String, dynamic>.from(jsonDecode(raw) as Map));
    } catch (_) {
      return const EqualizerSettings();
    }
  }

  Future<void> saveEqualizer(EqualizerSettings settings) async =>
      (await SharedPreferences.getInstance())
          .setString('equalizer_v1', jsonEncode(settings.toJson()));
}
