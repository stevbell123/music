import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/song.dart';
import 'youtube_source.dart';

class ImportTrack {
  final String title;
  final String artist;
  const ImportTrack(this.title, this.artist);
}

class ImportSource {
  final String name;
  final List<ImportTrack> tracks;
  const ImportSource(this.name, this.tracks);
}

class ImportException implements Exception {
  final String message;
  const ImportException(this.message);
  @override
  String toString() => message;
}

/// Impor playlist Spotify tanpa akun/API key:
///  - lewat link playlist/album publik (halaman embed Spotify), atau
///  - lewat file CSV dari exportify.app (untuk playlist pribadi/panjang).
/// Lalu tiap lagu dicari padanannya di YouTube Music.
class SpotifyImporter {
  SpotifyImporter(this._source, {http.Client? client})
      : _client = client ?? http.Client();

  final YoutubeSource _source;
  final http.Client _client;

  static final _linkPattern =
      RegExp(r'(playlist|album)[/:]([A-Za-z0-9]{10,})');

  Future<ImportSource> fromLink(String link) async {
    final match = _linkPattern.firstMatch(link.trim());
    if (match == null) {
      throw const ImportException(
          'Link tidak dikenali. Contoh: https://open.spotify.com/playlist/...');
    }
    final type = match.group(1);
    final id = match.group(2);

    final http.Response response;
    try {
      response = await _client.get(
        Uri.parse('https://open.spotify.com/embed/$type/$id'),
        headers: {
          'User-Agent':
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36',
          'Accept-Language': 'id,en;q=0.8',
        },
      ).timeout(const Duration(seconds: 15));
    } catch (e) {
      throw ImportException('Gagal membuka Spotify: $e');
    }
    if (response.statusCode != 200) {
      throw ImportException(
          'Spotify menolak (kode ${response.statusCode}). Pastikan playlist-nya publik.');
    }

    final script = RegExp(
            r'<script id="__NEXT_DATA__" type="application/json">(.*?)</script>',
            dotAll: true)
        .firstMatch(response.body);
    if (script == null) {
      throw const ImportException(
          'Format halaman Spotify berubah. Coba impor lewat file CSV.');
    }

    try {
      final data = jsonDecode(script.group(1)!) as Map<String, dynamic>;
      final entity = data['props']['pageProps']['state']['data']['entity']
          as Map<String, dynamic>;
      final name = (entity['name'] ?? entity['title'] ?? 'Playlist Spotify') as String;
      final list = (entity['trackList'] as List?) ?? const [];
      final tracks = list
          .map((t) => ImportTrack(
                _clean(t['title'] as String? ?? ''),
                _clean(t['subtitle'] as String? ?? ''),
              ))
          .where((t) => t.title.isNotEmpty)
          .toList();
      if (tracks.isEmpty) {
        throw const ImportException('Playlist kosong atau tidak bisa dibaca.');
      }
      return ImportSource(name, tracks);
    } on ImportException {
      rethrow;
    } catch (_) {
      throw const ImportException(
          'Data Spotify tidak bisa dibaca. Coba impor lewat file CSV.');
    }
  }

  /// CSV dari exportify.app: kolom "Track Name" dan "Artist Name(s)".
  ImportSource fromCsv(String name, String csv) {
    final rows = _parseCsv(csv);
    if (rows.length < 2) throw const ImportException('File CSV kosong.');
    final header = rows.first.map((h) => h.toLowerCase().trim()).toList();
    final titleCol = header.indexWhere((h) => h == 'track name' || h == 'name');
    final artistCol = header.indexWhere((h) => h.startsWith('artist name'));
    if (titleCol == -1) {
      throw const ImportException('Kolom "Track Name" tidak ditemukan di CSV.');
    }
    final tracks = <ImportTrack>[];
    for (final row in rows.skip(1)) {
      if (row.length <= titleCol) continue;
      final title = _clean(row[titleCol]);
      if (title.isEmpty) continue;
      final artist = artistCol != -1 && row.length > artistCol
          ? _clean(row[artistCol]).split(RegExp(r'[;,]')).first.trim()
          : '';
      tracks.add(ImportTrack(title, artist));
    }
    if (tracks.isEmpty) throw const ImportException('Tidak ada lagu di CSV.');
    return ImportSource(name, tracks);
  }

  /// Cari padanan satu lagu di YouTube Music. Null kalau tidak ketemu.
  Future<Song?> match(ImportTrack track) async {
    final firstArtist = track.artist.split(',').first.trim();
    final results = await _source.search('${track.title} $firstArtist'.trim());
    if (results.isEmpty) return null;
    final a = firstArtist.toLowerCase();
    if (a.isNotEmpty) {
      for (final s in results.take(5)) {
        if (s.artist.toLowerCase().contains(a) || a.contains(s.artist.toLowerCase())) {
          return s;
        }
      }
    }
    return results.first;
  }

  static String _clean(String s) =>
      s.replaceAll(' ', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

  /// Parser CSV sederhana yang mendukung tanda kutip & koma di dalamnya.
  static List<List<String>> _parseCsv(String input) {
    final rows = <List<String>>[];
    var row = <String>[];
    final field = StringBuffer();
    var inQuotes = false;
    for (var i = 0; i < input.length; i++) {
      final c = input[i];
      if (inQuotes) {
        if (c == '"') {
          if (i + 1 < input.length && input[i + 1] == '"') {
            field.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          field.write(c);
        }
      } else if (c == '"') {
        inQuotes = true;
      } else if (c == ',') {
        row.add(field.toString());
        field.clear();
      } else if (c == '\n' || c == '\r') {
        if (c == '\r' && i + 1 < input.length && input[i + 1] == '\n') i++;
        row.add(field.toString());
        field.clear();
        if (row.any((f) => f.isNotEmpty)) rows.add(row);
        row = <String>[];
      } else {
        field.write(c);
      }
    }
    row.add(field.toString());
    if (row.any((f) => f.isNotEmpty)) rows.add(row);
    if (rows.isNotEmpty && rows.first.isNotEmpty) {
      rows.first[0] = rows.first[0].replaceFirst('﻿', '');
    }
    return rows;
  }
}
