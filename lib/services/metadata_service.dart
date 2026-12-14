import 'dart:convert';

import 'package:http/http.dart' as http;

import 'music_api.dart';

/// Membersihkan judul dari tag seperti "(Official Audio)" atau "[Lyrics]".
String cleanTitle(String title) => title
    .replaceAll(
        RegExp(r'\[.*?\]|\(.*?\)|Remix|Audio|Official|Lyrics|Lyric',
            caseSensitive: false),
        '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

String placeholderArt(String title) =>
    'https://ui-avatars.com/api/?name=${Uri.encodeComponent(title)}&background=000&color=00E5FF&size=512';

/// Cover album (iTunes) dan lirik (server sendiri, LRCLIB, lyrics.ovh).
class MetadataService {
  final MusicApi _api;
  final http.Client _client;

  MetadataService(this._api, {http.Client? client})
      : _client = client ?? http.Client();

  Future<String> albumArt(String title, String artist) async {
    try {
      final term = Uri.encodeComponent('${cleanTitle(title)} $artist');
      final url = Uri.parse(
          'https://itunes.apple.com/search?term=$term&entity=song&limit=1');
      final response =
          await _client.get(url).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final results = jsonDecode(response.body)['results'] as List?;
        if (results != null && results.isNotEmpty) {
          final img = results[0]['artworkUrl100'] as String;
          return img.replaceAll('100x100bb', '512x512bb');
        }
      }
    } catch (_) {}
    return placeholderArt(title);
  }

  Future<String> lyrics(String title, String artist) async {
    final clean = cleanTitle(title);
    final query = '$clean $artist';

    // 1. Server sendiri
    final own = await _api.lyrics(query);
    if (own != null) return own;

    // 2. LRCLIB
    try {
      final url = Uri.parse('https://lrclib.net/api/search')
          .replace(queryParameters: {'q': query});
      final response =
          await _client.get(url).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as List?;
        if (data != null && data.isNotEmpty && data[0]['plainLyrics'] != null) {
          return data[0]['plainLyrics'] as String;
        }
      }
    } catch (_) {}

    // 3. lyrics.ovh
    try {
      final url = Uri.parse(
          'https://api.lyrics.ovh/v1/${Uri.encodeComponent(artist)}/${Uri.encodeComponent(clean)}');
      final response =
          await _client.get(url).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final lyrics = jsonDecode(response.body)['lyrics'];
        if (lyrics != null) return lyrics as String;
      }
    } catch (_) {}

    return 'Maaf, lirik tidak ditemukan.';
  }
}
