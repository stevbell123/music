import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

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

  /// Batas riwayat supaya penyimpanan tetap kecil.
  static const maxHistory = 300;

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

  /// Format masih sama seperti versi lama: nama playlist -> list judul.
  /// Akan diubah ke list [Song] saat fitur playlist penuh dikerjakan.
  Future<Map<String, List<String>>> loadPlaylists() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_playlistsKey);
    if (raw == null) return {};
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return decoded.map((k, v) => MapEntry(k, List<String>.from(v)));
  }

  Future<void> savePlaylists(Map<String, List<String>> playlists) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_playlistsKey, jsonEncode(playlists));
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
}
