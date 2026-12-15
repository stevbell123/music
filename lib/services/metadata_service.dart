import 'dart:convert';

import 'package:http/http.dart' as http;

/// Membersihkan judul dari tag seperti "(Official Audio)" atau "[Lyrics]".
String cleanTitle(String title) => title
    .replaceAll(
        RegExp(r'\[.*?\]|\(.*?\)|Official|Lyrics|Lyric|Audio',
            caseSensitive: false),
        '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

String placeholderArt(String title) =>
    'https://ui-avatars.com/api/?name=${Uri.encodeComponent(title)}&background=000&color=00E5FF&size=512';

/// Lirik dari LRCLIB, cadangan lyrics.ovh.
class MetadataService {
  final http.Client _client;
  MetadataService({http.Client? client}) : _client = client ?? http.Client();

  Future<String> lyrics(String title, String artist) async {
    final clean = cleanTitle(title);

    // 1. LRCLIB (pencocokan tepat judul + artis)
    try {
      final url = Uri.parse('https://lrclib.net/api/get').replace(
          queryParameters: {'track_name': clean, 'artist_name': artist});
      final response =
          await _client.get(url).timeout(const Duration(seconds: 6));
      if (response.statusCode == 200) {
        final plain = jsonDecode(response.body)['plainLyrics'];
        if (plain is String && plain.isNotEmpty) return plain;
      }
    } catch (_) {}

    // 2. LRCLIB (pencarian bebas)
    try {
      final url = Uri.parse('https://lrclib.net/api/search')
          .replace(queryParameters: {'q': '$clean $artist'});
      final response =
          await _client.get(url).timeout(const Duration(seconds: 6));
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
          await _client.get(url).timeout(const Duration(seconds: 6));
      if (response.statusCode == 200) {
        final lyrics = jsonDecode(response.body)['lyrics'];
        if (lyrics is String) return lyrics;
      }
    } catch (_) {}

    return 'Maaf, lirik tidak ditemukan.';
  }
}
