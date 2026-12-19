import 'package:flutter/services.dart';

import '../models/song.dart';
import 'song_text.dart';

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

  /// Kenyaringan dari YouTube (dB di atas patokan). Null kalau tidak ada.
  final double? loudnessDb;

  const ResolvedStream({
    required this.url,
    required this.headers,
    required this.bitrateKbps,
    required this.format,
    required this.mimeType,
    required this.contentLength,
    required this.song,
    this.loudnessDb,
  });

  /// Contoh: "opus · 132 kbps".
  String get info => bitrateKbps > 0 ? '$format · $bitrateKbps kbps' : format;
}

class Artist {
  final String name;
  final String? artUrl;

  /// Link channel YouTube artis (untuk rilisan terbaru).
  final String? url;
  const Artist(this.name, this.artUrl, {this.url});
}

class Album {
  final String title;
  final String artist;
  final String url;
  final String? artUrl;
  const Album({required this.title, required this.artist, required this.url, this.artUrl});
}

/// Folder penyimpanan aplikasi (dari Android).
class AppDirs {
  final String files;

  /// Tidak ikut backup otomatis Google (untuk file besar).
  final String noBackup;

  /// Boleh dihapus sistem kapan saja saat memori HP penuh.
  final String cache;
  const AppDirs({required this.files, required this.noBackup, required this.cache});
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

  Future<List<Map<dynamic, dynamic>>> _list(
      String method, Map<String, dynamic> args, String failure) async {
    try {
      return await _channel.invokeListMethod<Map<dynamic, dynamic>>(method, args) ??
          const [];
    } on PlatformException catch (e) {
      throw SourceException('$failure: ${e.message}');
    } on MissingPluginException {
      throw const SourceException(
          'Sumber YouTube hanya tersedia di aplikasi Android.');
    }
  }

  static Iterable<Song> _songs(List<Map<dynamic, dynamic>> items) => items
      .map((m) => Song(
            videoId: m['videoId'] as String?,
            title: m['title'] as String? ?? 'Tanpa judul',
            artist: m['artist'] as String? ?? 'Unknown',
            artUrl: m['thumbnail'] as String?,
            durationSec: (m['durationSec'] as num?)?.toInt(),
          ))
      .where((s) => s.videoId != null);

  Future<List<Song>> search(String query) async =>
      _songs(await _list('search', {'query': query}, 'Gagal mencari')).toList();

  /// Lagu yang mirip dengan [videoId] (radio YouTube Music).
  Future<List<Song>> mix(String videoId) async =>
      _songs(await _list('mix', {'videoId': videoId}, 'Gagal memuat radio'))
          .map(tidyVideoSong)
          .toList();

  Future<List<Artist>> searchArtists(String query) async =>
      (await _list('searchArtists', {'query': query}, 'Gagal mencari artis'))
          .map((m) => Artist(m['name'] as String? ?? 'Unknown', m['thumbnail'] as String?,
              url: m['url'] as String?))
          .toList();

  /// Saran kata kunci saat mengetik, seperti di kolom cari YouTube.
  Future<List<String>> suggest(String query) async {
    try {
      return await _channel.invokeListMethod<String>('suggest', {'query': query}) ?? const [];
    } catch (_) {
      return const [];
    }
  }

  /// Rilisan terbaru artis: [Album] atau [Song], terbaru dulu. [channelUrl]
  /// adalah channel yang dipakai (simpan supaya tidak perlu mencari lagi).
  Future<(String?, List<Object>)> releases(String name, {String? channelUrl}) async {
    final Map<dynamic, dynamic> data;
    try {
      data = await _channel.invokeMapMethod<dynamic, dynamic>(
              'releases', {'name': name, 'url': channelUrl}) ??
          const {};
    } on PlatformException catch (e) {
      throw SourceException('Gagal memuat rilisan: ${e.message}');
    } on MissingPluginException {
      throw const SourceException('Sumber YouTube hanya tersedia di aplikasi Android.');
    }
    final items = (data['items'] as List? ?? const []).cast<Map<dynamic, dynamic>>();
    return (data['url'] as String?, <Object>[
      for (final m in items)
        if (m['kind'] == 'album')
          Album(
            title: m['title'] as String? ?? 'Tanpa judul',
            artist: m['artist'] as String? ?? 'Unknown',
            url: m['url'] as String,
            artUrl: m['thumbnail'] as String?,
          )
        else if (m['videoId'] != null)
          Song(
            videoId: m['videoId'] as String,
            title: m['title'] as String? ?? 'Tanpa judul',
            artist: m['artist'] as String? ?? 'Unknown',
            artUrl: m['thumbnail'] as String?,
            durationSec: (m['durationSec'] as num?)?.toInt(),
          ),
    ]);
  }

  /// Simpan file cadangan ke Download/ArchiveMusic. Mengembalikan lokasinya.
  Future<String> saveBackup(String name, String text, {int keep = 3}) async {
    try {
      return await _channel.invokeMethod<String>(
              'saveBackup', {'name': name, 'text': text, 'keep': keep}) ??
          name;
    } on PlatformException catch (e) {
      throw SourceException('Gagal menyimpan cadangan: ${e.message}');
    } on MissingPluginException {
      throw const SourceException('Cadangan otomatis hanya ada di aplikasi Android.');
    }
  }

  /// Pintasan ikon yang membuka aplikasi: resume, favorites, offline.
  Future<String?> takeShortcut() async {
    try {
      return await _channel.invokeMethod<String>('takeShortcut');
    } catch (_) {
      return null;
    }
  }

  Future<List<Album>> searchAlbums(String query) async =>
      (await _list('searchAlbums', {'query': query}, 'Gagal mencari album'))
          .map((m) => Album(
                title: m['title'] as String? ?? 'Tanpa judul',
                artist: m['artist'] as String? ?? 'Unknown',
                url: m['url'] as String,
                artUrl: m['thumbnail'] as String?,
              ))
          .toList();

  /// Isi album. Nama artis & cover mengikuti albumnya, karena data per lagu
  /// dari YouTube memakai nama channel dan gambar video.
  Future<List<Song>> albumSongs(Album album) async =>
      _songs(await _list('album', {'url': album.url}, 'Gagal membuka album'))
          .map((s) => Song(
                videoId: s.videoId,
                title: s.title,
                artist: album.artist,
                artUrl: album.artUrl ?? s.artUrl,
                durationSec: s.durationSec,
              ))
          .toList();

  /// Null kalau bukan di Android (mis. saat tes).
  Future<AppDirs?> dirs() async {
    try {
      final m = await _channel.invokeMapMethod<String, String>('dirs');
      if (m == null) return null;
      return AppDirs(files: m['files']!, noBackup: m['noBackup']!, cache: m['cache']!);
    } catch (_) {
      return null;
    }
  }

  /// False kalau HP tidak mendukung equalizer.
  Future<bool> applyEqualizer({
    required int? session,
    required bool enabled,
    required List<int> gains,
    required int bass,
  }) async {
    try {
      return await _channel.invokeMethod<bool>('equalizer', {
            'session': session,
            'enabled': enabled,
            'gains': gains,
            'bass': bass,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<void> updateWidget(Song? song, {required bool playing, String? art}) async {
    try {
      await _channel.invokeMethod<void>('widget', {
        'title': song?.title,
        'artist': song?.artist,
        'art': art,
        'playing': playing,
      });
    } catch (_) {}
  }

  /// Perintah dari widget (previous, toggle, next, refreshWidget) dan
  /// pintasan ikon ("shortcut:resume" dan seterusnya).
  void onControl(void Function(String command) handler) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'control') handler(call.arguments as String);
    });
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
        loudnessDb: (m['loudnessDb'] as num?)?.toDouble(),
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
