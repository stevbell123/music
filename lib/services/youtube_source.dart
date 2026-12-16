import 'package:flutter/services.dart';

import '../models/song.dart';

/// [auto]: Wi-Fi = Tinggi, data seluler = Seimbang.
/// [compat]: dipakai otomatis saat coba ulang (M4A/AAC, paling kompatibel).
enum AudioQuality { auto, high, balanced, saver, compat }

/// Hasil resolve link audio untuk satu lagu.
class ResolvedStream {
  final String url;
  final Map<String, String> headers;
  final int bitrateKbps;
  final String format;
  final String mimeType;

  /// Ukuran file audio dalam byte.
  final int contentLength;
  final Song song;

  const ResolvedStream({
    required this.url,
    required this.headers,
    required this.bitrateKbps,
    required this.format,
    required this.mimeType,
    required this.contentLength,
    required this.song,
  });
}

class SourceException implements Exception {
  final String message;
  const SourceException(this.message);
  @override
  String toString() => message;
}

/// Pencarian dan pengambilan audio dari YouTube Music, dijalankan di HP
/// lewat NewPipeExtractor (kode Java di android/app/src/main/java).
class YoutubeSource {
  static const _channel = MethodChannel('archivemusic/youtube');

  Future<List<Song>> search(String query) async {
    try {
      final result = await _channel
          .invokeListMethod<Map<dynamic, dynamic>>('search', {'query': query});
      return (result ?? const [])
          .map((m) => Song(
                videoId: m['videoId'] as String?,
                title: m['title'] as String? ?? 'Tanpa judul',
                artist: m['artist'] as String? ?? 'Unknown',
                artUrl: m['thumbnail'] as String?,
                durationSec: (m['durationSec'] as num?)?.toInt(),
              ))
          .where((s) => s.videoId != null)
          .toList();
    } on PlatformException catch (e) {
      throw SourceException('Gagal mencari: ${e.message}');
    } on MissingPluginException {
      throw const SourceException(
          'Sumber YouTube hanya tersedia di aplikasi Android.');
    }
  }

  /// [urgent]: ketukan pengguna; membatalkan permintaan urgent sebelumnya.
  Future<ResolvedStream> resolve(Song song, AudioQuality quality,
      {bool urgent = false}) async {
    final id = song.videoId;
    if (id == null) throw const SourceException('Lagu tidak punya videoId');
    try {
      final m = await _channel.invokeMapMethod<String, dynamic>('stream', {
        'videoId': id,
        'urgent': urgent,
        'quality': switch (quality) {
          AudioQuality.saver => 'saver',
          AudioQuality.balanced => 'balanced',
          AudioQuality.compat => 'compat',
          _ => 'high',
        },
      });
      if (m == null) throw const SourceException('Respons kosong');
      final ua = m['userAgent'] as String?;
      final bitrate = (m['bitrateKbps'] as num?)?.toInt() ?? 0;
      return ResolvedStream(
        url: m['url'] as String,
        headers: ua == null ? const {} : {'User-Agent': ua},
        // NewPipe memberi bitrate dalam kbps.
        bitrateKbps: bitrate,
        format: m['format'] as String? ?? '?',
        mimeType: m['mimeType'] as String? ?? 'audio/mp4',
        contentLength: (m['contentLength'] as num).toInt(),
        song: song.copyWith(
          artUrl: song.artUrl ?? m['thumbnail'] as String?,
          durationSec: song.durationSec ?? (m['durationSec'] as num?)?.toInt(),
        ),
      );
    } on PlatformException catch (e) {
      throw SourceException('Gagal mengambil audio: ${e.message}');
    } on MissingPluginException {
      throw const SourceException(
          'Sumber YouTube hanya tersedia di aplikasi Android.');
    }
  }

  /// True kalau koneksi berbayar (data seluler / hotspot).
  Future<bool> isMetered() async {
    try {
      return await _channel.invokeMethod<bool>('isMetered') ?? true;
    } catch (_) {
      return true;
    }
  }

  Future<String> extractorVersion() async {
    try {
      return await _channel.invokeMethod<String>('version') ?? '?';
    } catch (_) {
      return '?';
    }
  }
}
