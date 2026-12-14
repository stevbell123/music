import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/song.dart';
import 'youtube_source.dart';

/// Penyimpanan lokal untuk lagu favorit dan playlist.
class LibraryStorage {
  static const _favoritesKey = 'favorite_songs_v2';
  static const _legacyFavoritesKey = 'liked_songs';
  static const _playlistsKey = 'custom_playlists';
  static const _qualityKey = 'audio_quality';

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
    return prefs.getString(_qualityKey) == 'saver'
        ? AudioQuality.saver
        : AudioQuality.high;
  }

  Future<void> saveQuality(AudioQuality quality) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_qualityKey, quality.name);
  }
}
