import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/song.dart';
import 'desktop_engine.dart';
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

/// Pencarian dan pengambilan audio dari YouTube Music lewat
/// NewPipeExtractor. Di HP lewat bridge Java (android/app/src/main/java),
/// di PC lewat [DesktopEngine] yang menjalankan kode Java yang sama.
class YoutubeSource {
  YoutubeSource({DesktopEngine? engine})
      : _engine = engine ?? (isWindows ? DesktopEngine.windows() : null);

  static const _channel = MethodChannel('archivemusic/youtube');
  final DesktopEngine? _engine;

  /// True di versi PC (Windows).
  static bool get isWindows => !kIsWeb && Platform.isWindows;

  /// Panggil bridge (HP) atau mesin (PC). Error menjadi [SourceException].
  Future<Object?> _invoke(String method, Map<String, Object?> args, String failure) async {
    try {
      final engine = _engine;
      if (engine != null) return await engine.call(method, args);
      return await _channel.invokeMethod<Object?>(method, args);
    } on PlatformException catch (e) {
      throw SourceException('$failure: ${e.message}');
    } on EngineException catch (e) {
      throw SourceException('$failure: ${e.message}');
    } on MissingPluginException {
      throw const SourceException(
          'Sumber YouTube hanya tersedia di aplikasi Android dan Windows.');
    }
  }

  Future<List<Map<dynamic, dynamic>>> _list(
      String method, Map<String, Object?> args, String failure) async {
    final result = await _invoke(method, args, failure);
    return result is List ? result.cast<Map<dynamic, dynamic>>() : const [];
  }

  /// Versi PC: nyalakan mesin lebih awal supaya pencarian pertama cepat.
  Future<void> warmUp() async => _engine?.warmUp();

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
      final result = await _invoke('suggest', {'query': query}, 'Gagal memuat saran');
      return result is List ? result.cast<String>() : const [];
    } catch (_) {
      return const [];
    }
  }

  /// Rilisan terbaru artis: [Album] atau [Song], terbaru dulu. [channelUrl]
  /// adalah channel yang dipakai (simpan supaya tidak perlu mencari lagi).
  Future<(String?, List<Object>)> releases(String name, {String? channelUrl}) async {
    final result = await _invoke(
        'releases', {'name': name, 'url': channelUrl}, 'Gagal memuat rilisan');
    final data = result is Map ? result : const {};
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

  /// Simpan file cadangan ke Download/ArchiveMusic (HP) atau
  /// Dokumen\ArchiveMusic (PC). Mengembalikan lokasinya.
  Future<String> saveBackup(String name, String text, {int keep = 3}) async {
    if (isWindows) return _saveBackupWindows(name, text, keep);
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

  Future<String> _saveBackupWindows(String name, String text, int keep) async {
    final home = Platform.environment['USERPROFILE'] ?? Directory.systemTemp.path;
    final dir = await Directory('$home\\Documents\\ArchiveMusic').create(recursive: true);
    final file = File('${dir.path}\\$name');
    await file.writeAsString(text, flush: true);
    final old = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.uri.pathSegments.last.startsWith('ArchiveMusic-cadangan-'))
        .toList()
      ..sort((a, b) => b.path.compareTo(a.path));
    for (final f in old.skip(keep)) {
      await f.delete().catchError((_) => f);
    }
    return file.path;
  }

  /// Pintasan ikon yang membuka aplikasi: resume, favorites, offline.
  Future<String?> takeShortcut() async {
    if (isWindows) return null;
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

  /// Null kalau bukan di Android/Windows (mis. saat tes).
  Future<AppDirs?> dirs() async {
    if (isWindows) {
      final env = Platform.environment;
      final local = env['LOCALAPPDATA'] ?? Directory.systemTemp.path;
      final roaming = env['APPDATA'] ?? local;
      final dirs = AppDirs(
        files: '$roaming\\ArchiveMusic',
        noBackup: '$local\\ArchiveMusic',
        cache: '$local\\ArchiveMusic\\Cache',
      );
      for (final path in [dirs.files, dirs.noBackup, dirs.cache]) {
        await Directory(path).create(recursive: true);
      }
      return dirs;
    }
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
    if (isWindows) return false;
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
    if (isWindows) return;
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
    if (isWindows) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'control') handler(call.arguments as String);
    });
  }

  /// [urgent]: ketukan pengguna; membatalkan permintaan urgent sebelumnya.
  Future<ResolvedStream> resolve(Song song, AudioQuality quality,
      {bool urgent = false}) async {
    final id = song.videoId;
    if (id == null) throw const SourceException('Lagu tidak punya videoId');
    final result = await _invoke(
        'stream',
        {
          'videoId': id,
          'urgent': urgent,
          'quality': switch (quality) {
            AudioQuality.saver => 'saver',
            AudioQuality.balanced => 'balanced',
            AudioQuality.compat => 'compat',
            _ => 'high',
          },
        },
        'Gagal mengambil audio');
    if (result is! Map) throw const SourceException('Respons kosong');
    final m = Map<String, dynamic>.from(result);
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
  }

  /// True kalau koneksi berbayar (data seluler / hotspot). PC: selalu false.
  Future<bool> isMetered() async {
    if (isWindows) return false;
    try {
      return await _channel.invokeMethod<bool>('isMetered') ?? true;
    } catch (_) {
      return true;
    }
  }

  Future<String> extractorVersion() async {
    try {
      return '${await _invoke('version', const {}, 'Gagal') ?? '?'}';
    } catch (_) {
      return '?';
    }
  }
}
