import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:just_audio/just_audio.dart';

import 'cache_writer.dart';

/// Sumber audio yang mengunduh per potongan (header `Range` terbatas).
///
/// Server audio YouTube memperlambat permintaan tanpa batas akhir (yang
/// dikirim ExoPlayer) sampai beberapa KB/detik, di bawah kebutuhan
/// pemutaran, sehingga lagu macet di buffering. Permintaan per potongan
/// dilayani dengan kecepatan penuh.
// ignore: experimental_member_use
class ChunkedAudioSource extends StreamAudioSource {
  ChunkedAudioSource(
    this._uri, {
    required this.length,
    required this.contentType,
    this.headers = const {},
    this.refresh,
    this.cache,
    this.chunkSize = 512 * 1024,
    this.burstChunks = 4,
    this.pace = const Duration(seconds: 5),
    this.retryDelay = const Duration(seconds: 1),
    super.tag,
  });

  static const _maxFailures = 3;
  static const _timeout = Duration(seconds: 10);
  static final HttpClient _client = HttpClient()..connectionTimeout = _timeout;

  Uri _uri;

  /// Ukuran seluruh file audio dalam byte.
  final int length;
  final String contentType;
  final Map<String, String> headers;

  /// Minta link baru saat link lama ditolak di tengah lagu. Null kalau
  /// link baru menunjuk ke file yang berbeda.
  final Future<Uri?> Function()? refresh;

  /// Kalau diisi, audio yang diterima ikut disimpan ke file.
  final CacheWriter? cache;

  final int chunkSize;

  /// Potongan awal yang diunduh tanpa jeda; sesudahnya diberi jeda [pace]
  /// supaya lagu panjang tidak menumpuk di memori dan hemat kuota.
  final int burstChunks;
  final Duration pace;
  final Duration retryDelay;

  @override
  // ignore: experimental_member_use
  Future<StreamAudioResponse> request([int? start, int? end]) async {
    final from = start ?? 0;
    final to = min(end ?? length, length);
    // ignore: experimental_member_use
    return StreamAudioResponse(
      sourceLength: length,
      contentLength: max(to - from, 0),
      offset: from,
      contentType: contentType,
      stream: _read(from, to),
    );
  }

  Stream<List<int>> _read(int from, int to) async* {
    var position = from;
    var chunks = 0;
    var failures = 0;
    while (position < to) {
      if (chunks >= burstChunks) await Future<void>.delayed(pace);
      final chunkEnd = min(position + chunkSize, to);
      try {
        final response = await _get(position, chunkEnd);
        await for (final data in response.timeout(_timeout)) {
          cache?.write(position, data);
          position += data.length;
          yield data;
        }
        if (position < chunkEnd) {
          throw const HttpException('Koneksi terputus di tengah potongan');
        }
        chunks++;
        failures = 0;
      } on _RejectedException {
        if (++failures > _maxFailures || refresh == null) rethrow;
        final fresh = await refresh!();
        if (fresh == null) rethrow;
        _uri = fresh;
      } on Exception {
        // Gangguan jaringan: lanjutkan dari byte terakhir yang diterima.
        if (++failures > _maxFailures) rethrow;
        await Future<void>.delayed(retryDelay);
      }
    }
  }

  Future<HttpClientResponse> _get(int from, int to) async {
    final request = await _client.getUrl(_uri);
    request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    headers.forEach(request.headers.set);
    request.headers.set(HttpHeaders.rangeHeader, 'bytes=$from-${to - 1}');
    final response = await request.close().timeout(_timeout);
    if (response.statusCode != HttpStatus.partialContent) {
      unawaited(response.drain<void>().catchError((_) {}));
      throw _RejectedException(response.statusCode);
    }
    return response;
  }
}

class _RejectedException implements Exception {
  const _RejectedException(this.statusCode);
  final int statusCode;
  @override
  String toString() => 'Server audio membalas HTTP $statusCode';
}
