import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/song.dart';
import '../player/cache_writer.dart';
import '../player/chunked_audio_source.dart';
import 'json_file.dart';
import 'youtube_source.dart';

/// Satu lagu yang filenya ada di HP.
class OfflineEntry {
  OfflineEntry({
    required this.song,
    required this.path,
    required this.info,
    required this.quality,
    required this.bytes,
    required this.downloaded,
    required this.usedAt,
    this.artPath,
    this.loudnessDb,
  });

  final Song song;
  final String path;

  /// Contoh: "opus · 132 kbps".
  final String info;
  final AudioQuality quality;
  final int bytes;

  /// True = diunduh pengguna (tidak pernah dihapus otomatis).
  /// False = cache lagu yang pernah diputar.
  final bool downloaded;
  final String? artPath;

  /// Kenyaringan dari YouTube, untuk meratakan volume saat offline.
  final double? loudnessDb;
  DateTime usedAt;

  Map<String, dynamic> toJson() => {
        'song': song.toJson(),
        'path': path,
        'info': info,
        'quality': quality.name,
        'bytes': bytes,
        'downloaded': downloaded,
        'usedAt': usedAt.millisecondsSinceEpoch,
        if (artPath != null) 'art': artPath,
        if (loudnessDb != null) 'loud': loudnessDb,
      };

  factory OfflineEntry.fromJson(Map<String, dynamic> j) => OfflineEntry(
        song: Song.fromJson(Map<String, dynamic>.from(j['song'] as Map)),
        path: j['path'] as String,
        info: j['info'] as String? ?? '',
        quality: AudioQuality.values.asNameMap()[j['quality']] ?? AudioQuality.high,
        bytes: (j['bytes'] as num?)?.toInt() ?? 0,
        downloaded: j['downloaded'] == true,
        usedAt: DateTime.fromMillisecondsSinceEpoch((j['usedAt'] as num?)?.toInt() ?? 0),
        artPath: j['art'] as String?,
        loudnessDb: (j['loud'] as num?)?.toDouble(),
      );
}

/// Lagu di HP: unduhan (permanen) dan cache (otomatis, dibatasi ukurannya
/// dan yang paling lama tidak diputar dihapus dulu).
class OfflineStore extends ChangeNotifier {
  OfflineStore(this._source, {required this.qualityFor, required this.locate});

  final YoutubeSource _source;

  /// Kualitas yang dipakai sekarang (tergantung jaringan & pengaturan).
  final Future<AudioQuality> Function() qualityFor;

  /// Cari videoId untuk lagu lama yang belum punya.
  final Future<Song> Function(Song song) locate;

  static const defaultCacheLimit = 300 * 1024 * 1024;

  /// Cover yang tersimpan: url asli -> path file. Dipakai CoverImage.
  static final Map<String, String> artFiles = {};

  final Map<String, OfflineEntry> _entries = {};
  final Queue<Song> _queue = Queue();
  final Map<String, Song> _failed = {};
  int _cacheLimit = defaultCacheLimit;

  /// Unduh pintar: lagu yang diunduh otomatis (kunci lagu), batas ukurannya
  /// (0 = mati), dan lagu yang sengaja dihapus pengguna (tidak diunduh lagi).
  final Set<String> _smart = {};
  final Set<String> _smartSkip = {};
  int _smartLimit = 0;

  JsonFile? _index;
  Directory? _downloadDir;
  Directory? _cacheDir;

  Song? _active;
  double _progress = 0;
  bool _cancelActive = false;
  bool _running = false;

  // ---------------------------------------------------------------- getters

  bool get available => _index != null;
  List<Song> get downloads {
    final list = _entries.values.where((e) => e.downloaded).toList()
      ..sort((a, b) => b.usedAt.compareTo(a.usedAt));
    return list.map((e) => e.song).toList();
  }

  int get downloadCount => _entries.values.where((e) => e.downloaded).length;
  int get downloadBytes => _sum(true);
  int get cacheBytes => _sum(false);
  int get cacheLimit => _cacheLimit;
  int get pendingCount => _queue.length + (_active == null ? 0 : 1);

  int get smartLimit => _smartLimit;
  Set<String> get smartSkip => Set.unmodifiable(_smartSkip);
  bool isSmart(Song song) => _smart.contains(song.key);
  Iterable<OfflineEntry> get _smartEntries =>
      _entries.values.where((e) => e.downloaded && _smart.contains(e.song.key));
  int get smartCount => _smartEntries.length;
  int get smartBytes => _smartEntries.fold(0, (sum, e) => sum + e.bytes);

  /// Semua lagu yang bisa diputar tanpa internet: unduhan dan cache.
  List<Song> get playable => _entries.values
      .where((e) => File(e.path).existsSync())
      .map((e) => e.song)
      .toList();
  int get failedCount => _failed.length;

  /// Ada antrean unduhan lama yang menunggu (aplikasi dibuka tanpa Wi-Fi).
  bool get isWaiting => _queue.isNotEmpty && !_running;
  void resume() => unawaited(_run());

  int _sum(bool downloaded) => _entries.values
      .where((e) => e.downloaded == downloaded)
      .fold(0, (sum, e) => sum + e.bytes);

  bool isDownloaded(Song song) => _entries[song.key]?.downloaded ?? false;
  bool isPending(Song song) => _active == song || _queue.contains(song);

  /// 0..1 kalau sedang diunduh, 0 kalau masih antre, null kalau tidak.
  double? progressOf(Song song) =>
      _active == song ? _progress : (_queue.contains(song) ? 0 : null);

  /// File lagu kalau ada. Cache bisa saja sudah dihapus oleh Android.
  OfflineEntry? entryFor(Song song) {
    final entry = _entries[song.key];
    if (entry == null) return null;
    if (File(entry.path).existsSync()) return entry;
    _forget(song.key);
    _save();
    return null;
  }

  // ------------------------------------------------------------------ init

  Future<void> init(AppDirs dirs) async {
    _downloadDir = await Directory('${dirs.noBackup}/lagu').create(recursive: true);
    _cacheDir = await Directory('${dirs.cache}/lagu').create(recursive: true);
    final index = JsonFile('${dirs.noBackup}/offline.json');
    final data = await index.read();
    if (data != null) {
      _cacheLimit = (data['cacheLimit'] as num?)?.toInt() ?? defaultCacheLimit;
      _smartLimit = (data['smartLimit'] as num?)?.toInt() ?? 0;
      _smart.addAll((data['smart'] as List? ?? const []).cast<String>());
      _smartSkip.addAll((data['smartSkip'] as List? ?? const []).cast<String>());
      for (final raw in data['entries'] as List? ?? const []) {
        final entry = OfflineEntry.fromJson(Map<String, dynamic>.from(raw as Map));
        _remember(entry);
      }
      for (final raw in data['pending'] as List? ?? const []) {
        _queue.add(Song.fromJson(Map<String, dynamic>.from(raw as Map)));
      }
    }
    _index = index;
    await _removeStrays();
    notifyListeners();
    // Lanjutkan unduhan yang terputus, tapi jangan diam-diam pakai kuota.
    if (_queue.isNotEmpty && !await _source.isMetered()) unawaited(_run());
  }

  /// Buang file sisa (unduhan/cache yang tidak selesai).
  Future<void> _removeStrays() async {
    String name(String path) => path.split(RegExp(r'[/\\]')).last;
    final known = {
      for (final e in _entries.values) ...[
        name(e.path),
        if (e.artPath != null) name(e.artPath!),
      ]
    };
    for (final dir in [_downloadDir!, _cacheDir!]) {
      await for (final file in dir.list()) {
        if (file is File && !known.contains(name(file.path))) {
          await file.delete().catchError((_) => file);
        }
      }
    }
  }

  void _remember(OfflineEntry entry) {
    _entries[entry.song.key] = entry;
    final url = entry.song.artUrl;
    if (url != null && entry.artPath != null) artFiles[url] = entry.artPath!;
  }

  OfflineEntry? _forget(String key) {
    final entry = _entries.remove(key);
    final url = entry?.song.artUrl;
    // Cover album yang sama bisa dipakai lagu lain.
    if (url != null && artFiles[url] == entry!.artPath) {
      artFiles.remove(url);
      for (final e in _entries.values) {
        if (e.song.artUrl == url && e.artPath != null) artFiles[url] = e.artPath!;
      }
    }
    return entry;
  }

  Future<void> _delete(String key) async {
    final entry = _forget(key);
    if (entry == null) return;
    for (final path in [entry.path, if (entry.artPath != null) entry.artPath!]) {
      await File(path).delete().catchError((_) => File(path));
    }
  }

  Future<void> _save() async => _index?.write({
        'cacheLimit': _cacheLimit,
        'smartLimit': _smartLimit,
        'smart': _smart.toList(),
        'smartSkip': _smartSkip.toList(),
        'entries': _entries.values.map((e) => e.toJson()).toList(),
        'pending': [
          if (_active != null) _active!.toJson(),
          ..._queue.map((s) => s.toJson()),
          ..._failed.values.map((s) => s.toJson()),
        ],
      });

  static String _fileName(Song song, String mimeType) {
    final id = song.key.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    return '$id.${mimeType.contains('webm') ? 'webm' : 'm4a'}';
  }

  // ----------------------------------------------------------------- cache

  /// Penulis cache untuk lagu yang akan diputar, atau null kalau tidak perlu.
  CacheWriter? cacheWriterFor(ResolvedStream stream, AudioQuality quality, String info) {
    final dir = _cacheDir;
    final song = stream.song;
    if (dir == null || !available || stream.contentLength > _cacheLimit) return null;
    if (isDownloaded(song)) return null;
    final part = File('${dir.path}/${_fileName(song, stream.mimeType)}'
        '.${DateTime.now().microsecondsSinceEpoch}');
    return CacheWriter(part, stream.contentLength, onComplete: () async {
      if (isDownloaded(song)) {
        await part.delete().catchError((_) => part);
        return;
      }
      await _delete(song.key);
      _remember(OfflineEntry(
        song: song,
        path: part.path,
        info: info,
        quality: quality,
        bytes: stream.contentLength,
        downloaded: false,
        usedAt: DateTime.now(),
        loudnessDb: stream.loudnessDb,
      ));
      await _trim();
      await _save();
      notifyListeners();
    });
  }

  void markUsed(OfflineEntry entry) {
    // Urutan daftar unduhan mengikuti waktu unduh, bukan waktu putar.
    if (entry.downloaded) return;
    entry.usedAt = DateTime.now();
    _save();
  }

  Future<void> _trim() async {
    final cached = _entries.values.where((e) => !e.downloaded).toList()
      ..sort((a, b) => a.usedAt.compareTo(b.usedAt));
    var total = cacheBytes;
    for (final entry in cached) {
      if (total <= _cacheLimit) break;
      total -= entry.bytes;
      await _delete(entry.song.key);
    }
  }

  /// [bytes] 0 = cache dimatikan.
  Future<void> setCacheLimit(int bytes) async {
    _cacheLimit = bytes;
    notifyListeners();
    await _trim();
    await _save();
    notifyListeners();
  }

  Future<void> clearCache() async {
    final keys =
        _entries.values.where((e) => !e.downloaded).map((e) => e.song.key).toList();
    for (final key in keys) {
      await _delete(key);
    }
    await _save();
    notifyListeners();
  }

  // ---------------------------------------------------------------- unduhan

  /// Masukkan ke antrean unduh. Mengembalikan jumlah lagu yang ditambahkan.
  /// [smart]: dari Unduh pintar. Unduhan biasa menjadikan lagu itu unduhan
  /// pengguna, jadi tidak ikut dihapus Unduh pintar.
  int download(Iterable<Song> songs, {bool smart = false}) {
    if (!available) return 0;
    var added = 0;
    var changed = false;
    for (final song in songs) {
      if (song.isLocal) continue; // sudah ada di PC
      if (!smart) {
        changed |= _smart.remove(song.key) | _smartSkip.remove(song.key);
      }
      if (isDownloaded(song) || isPending(song)) continue;
      if (smart) _smart.add(song.key);
      _failed.remove(song.key);
      _queue.add(song);
      added++;
    }
    if (added > 0 || changed) {
      _save();
      notifyListeners();
    }
    unawaited(_run());
    return added;
  }

  /// [bytes] 0 = Unduh pintar dimatikan (unduhannya ikut dihapus).
  Future<void> setSmartLimit(int bytes) async {
    _smartLimit = bytes;
    if (bytes == 0) {
      await syncSmart(const [], allowDownload: false);
    } else {
      await _save();
      notifyListeners();
    }
  }

  /// Samakan unduhan pintar dengan [wanted]: yang tidak dipilih lagi
  /// dihapus, yang belum ada diunduh (hanya kalau [allowDownload]).
  Future<void> syncSmart(List<Song> wanted, {required bool allowDownload}) async {
    if (!available) return;
    final keys = {for (final s in wanted) s.key};
    final stale = _smart.where((k) => !keys.contains(k)).toList();
    for (final key in stale) {
      _smart.remove(key);
      _queue.removeWhere((s) => s.key == key);
      _failed.remove(key);
      final entry = _entries[key];
      if (entry != null && entry.downloaded) await _delete(key);
    }
    if (allowDownload) download(wanted, smart: true);
    await _save();
    notifyListeners();
  }

  void retryFailed() {
    final songs = _failed.values.toList();
    _failed.clear();
    download(songs);
  }

  void cancelAll() {
    _queue.clear();
    _failed.clear();
    _cancelActive = _active != null;
    _save();
    notifyListeners();
  }

  /// Hapus unduhan, atau batalkan kalau belum selesai.
  Future<void> remove(Song song) async {
    if (_active == song) _cancelActive = true;
    // Dihapus sendiri oleh pengguna: Unduh pintar tidak mengunduhnya lagi.
    if (_smart.remove(song.key)) _smartSkip.add(song.key);
    _queue.remove(song);
    _failed.remove(song.key);
    await _delete(song.key);
    await _save();
    notifyListeners();
  }

  Future<void> _run() async {
    if (_running) return;
    _running = true;
    try {
      while (_queue.isNotEmpty) {
        // Unduh pintar hanya lewat Wi-Fi; dicoba lagi saat sinkron berikutnya.
        if (_smart.contains(_queue.first.key) && await _source.isMetered()) {
          _queue.removeFirst();
          continue;
        }
        final song = _active = _queue.removeFirst();
        _progress = 0;
        _cancelActive = false;
        notifyListeners();
        var ok = false;
        for (var attempt = 0; attempt < 2 && !ok && !_cancelActive; attempt++) {
          try {
            await _download(song);
            ok = true;
          } catch (_) {
            // Dicoba sekali lagi, lalu ditandai gagal.
          }
        }
        if (!ok && !_cancelActive) _failed[song.key] = song;
        _active = null;
        await _save();
        notifyListeners();
      }
    } finally {
      _active = null;
      _running = false;
    }
  }

  Future<void> _download(Song wanted) async {
    final song = wanted.videoId == null ? await locate(wanted) : wanted;
    final cached = entryFor(song);
    if (cached != null && cached.downloaded) return;

    final File file;
    final String info;
    final AudioQuality quality;
    final int bytes;
    final Song resolved;
    final double? loudnessDb;
    if (cached != null) {
      // Sudah ada di cache: tinggal disalin, tanpa kuota.
      final extension = cached.path.contains('.webm') ? 'audio/webm' : 'audio/mp4';
      file = await File(cached.path)
          .copy('${_downloadDir!.path}/${_fileName(song, extension)}');
      (info, quality, bytes, resolved) =
          (cached.info, cached.quality, cached.bytes, cached.song);
      loudnessDb = cached.loudnessDb;
    } else {
      quality = await qualityFor();
      final stream =
          await _source.resolve(song, quality).timeout(const Duration(seconds: 40));
      file = File('${_downloadDir!.path}/${_fileName(song, stream.mimeType)}');
      final writer = CacheWriter(file, stream.contentLength);
      try {
        final reader = ChunkedAudioSource(
          Uri.parse(stream.url),
          length: stream.contentLength,
          contentType: stream.mimeType,
          headers: stream.headers,
          // Jeda kecil supaya lagu yang sedang diputar tetap diutamakan.
          pace: const Duration(milliseconds: 250),
          refresh: () async {
            final fresh = await _source.resolve(song, quality);
            return fresh.contentLength == stream.contentLength ? Uri.parse(fresh.url) : null;
          },
        );
        var received = 0;
        // ignore: experimental_member_use
        await for (final data in (await reader.request()).stream) {
          if (_cancelActive) throw const _Cancelled();
          writer.write(received, data);
          received += data.length;
          final progress = received / stream.contentLength;
          if (progress - _progress >= 0.02) {
            _progress = progress;
            notifyListeners();
          }
        }
        if (!writer.isComplete) throw const FileSystemException('File tidak lengkap');
      } catch (_) {
        writer.discard();
        rethrow;
      }
      info = stream.info;
      bytes = stream.contentLength;
      resolved = stream.song;
      loudnessDb = stream.loudnessDb;
    }

    final art = await _downloadArt(resolved);
    if (_cancelActive) {
      await file.delete().catchError((_) => file);
      throw const _Cancelled();
    }
    await _delete(song.key);
    _remember(OfflineEntry(
      song: resolved,
      path: file.path,
      info: info,
      quality: quality,
      bytes: bytes,
      downloaded: true,
      usedAt: DateTime.now(),
      artPath: art,
      loudnessDb: loudnessDb,
    ));
  }

  Future<String?> _downloadArt(Song song) async {
    final url = song.artUrl;
    if (url == null) return null;
    try {
      final response =
          await http.get(Uri.parse(url)).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return null;
      final file = File('${_downloadDir!.path}/${_fileName(song, '')}.img');
      await file.writeAsBytes(response.bodyBytes);
      return file.path;
    } catch (_) {
      return null;
    }
  }
}

class _Cancelled implements Exception {
  const _Cancelled();
}

/// Contoh: 12,3 MB.
String formatBytes(int bytes) {
  final mb = bytes / (1024 * 1024);
  if (mb >= 1024) return '${(mb / 1024).toStringAsFixed(1).replaceAll('.', ',')} GB';
  return '${mb.toStringAsFixed(mb >= 10 || mb == 0 ? 0 : 1).replaceAll('.', ',')} MB';
}
