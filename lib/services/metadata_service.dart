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

class LyricLine {
  final Duration time;
  final String text;
  const LyricLine(this.time, this.text);
}

/// Lirik biasa + (kalau ada) lirik bertimestamp untuk mode karaoke.
class Lyrics {
  final String plain;
  final List<LyricLine>? synced;
  const Lyrics(this.plain, {this.synced});

  bool get hasSynced => synced != null && synced!.isNotEmpty;

  /// Baris yang sedang dinyanyikan di [pos] (-1 = sebelum baris pertama).
  /// Sedikit lebih awal (200 ms) supaya terasa pas dengan suara.
  static int indexAt(Duration pos, List<LyricLine> lines) {
    final p = pos + const Duration(milliseconds: 200);
    var i = -1;
    for (var j = 0; j < lines.length; j++) {
      if (lines[j].time <= p) {
        i = j;
      } else {
        break;
      }
    }
    return i;
  }

  static const notFound = Lyrics('Maaf, lirik tidak ditemukan.');

  /// Format LRC: "[01:23.45] teks". Satu baris bisa punya beberapa waktu.
  static List<LyricLine>? parseLrc(String? lrc) {
    if (lrc == null || lrc.trim().isEmpty) return null;
    final tag = RegExp(r'\[(\d+):(\d+)(?:[.:](\d+))?\]');
    final lines = <LyricLine>[];
    for (final raw in lrc.split('\n')) {
      final matches = tag.allMatches(raw).toList();
      if (matches.isEmpty) continue;
      final text = raw.substring(matches.last.end).trim();
      for (final m in matches) {
        final frac = m.group(3) ?? '0';
        final ms = int.parse(frac.padRight(3, '0').substring(0, 3));
        lines.add(LyricLine(
          Duration(
            minutes: int.parse(m.group(1)!),
            seconds: int.parse(m.group(2)!),
            milliseconds: ms,
          ),
          text,
        ));
      }
    }
    lines.sort((a, b) => a.time.compareTo(b.time));
    return lines.isEmpty ? null : lines;
  }
}

/// Lirik dari LRCLIB (dengan versi sinkron), cadangan lyrics.ovh.
class MetadataService {
  final http.Client _client;
  MetadataService({http.Client? client}) : _client = client ?? http.Client();

  Lyrics? _fromLrclib(dynamic json) {
    if (json is! Map) return null;
    final plain = json['plainLyrics'];
    final synced = Lyrics.parseLrc(json['syncedLyrics'] as String?);
    if ((plain is String && plain.isNotEmpty) || synced != null) {
      return Lyrics(
        plain is String && plain.isNotEmpty
            ? plain
            : synced!.map((l) => l.text).join('\n'),
        synced: synced,
      );
    }
    return null;
  }

  Future<Lyrics> lyrics(String title, String artist, {int? durationSec}) async {
    final clean = cleanTitle(title);

    // 1. LRCLIB pencocokan tepat (judul + artis + durasi)
    try {
      final params = {'track_name': clean, 'artist_name': artist};
      if (durationSec != null && durationSec > 0) params['duration'] = '$durationSec';
      final url = Uri.parse('https://lrclib.net/api/get').replace(queryParameters: params);
      final response = await _client.get(url).timeout(const Duration(seconds: 6));
      if (response.statusCode == 200) {
        final result = _fromLrclib(jsonDecode(response.body));
        if (result != null) return result;
      }
    } catch (_) {}

    // 2. LRCLIB pencarian bebas, utamakan yang punya lirik sinkron
    try {
      final url = Uri.parse('https://lrclib.net/api/search')
          .replace(queryParameters: {'q': '$clean $artist'});
      final response = await _client.get(url).timeout(const Duration(seconds: 6));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as List?;
        if (data != null && data.isNotEmpty) {
          final withSynced = data.firstWhere(
              (e) => e is Map && e['syncedLyrics'] != null,
              orElse: () => data.first);
          final result = _fromLrclib(withSynced);
          if (result != null) return result;
        }
      }
    } catch (_) {}

    // 3. lyrics.ovh (tanpa sinkron)
    try {
      final url = Uri.parse(
          'https://api.lyrics.ovh/v1/${Uri.encodeComponent(artist)}/${Uri.encodeComponent(clean)}');
      final response = await _client.get(url).timeout(const Duration(seconds: 6));
      if (response.statusCode == 200) {
        final lyrics = jsonDecode(response.body)['lyrics'];
        if (lyrics is String) return Lyrics(lyrics);
      }
    } catch (_) {}

    return Lyrics.notFound;
  }
}
