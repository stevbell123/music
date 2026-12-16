import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lagu/player/chunked_audio_source.dart';

void main() {
  final bytes = List<int>.generate(2500, (i) => i % 251);
  late HttpServer server;
  late List<String> ranges;
  // Path yang ditolak 403, mulai dari byte tertentu.
  late Map<String, int> rejectFrom;
  // Berapa kali koneksi diputus di tengah potongan.
  late int dropCount;

  Uri uri(String path) => Uri.parse('http://127.0.0.1:${server.port}$path');

  setUp(() async {
    ranges = [];
    rejectFrom = {};
    dropCount = 0;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final range = request.headers.value('range')!;
      ranges.add(range);
      final m = RegExp(r'^bytes=(\d+)-(\d+)$').firstMatch(range)!;
      final from = int.parse(m[1]!), to = int.parse(m[2]!) + 1;
      final limit = rejectFrom[request.uri.path];
      if (limit != null && from >= limit) {
        request.response.statusCode = 403;
        await request.response.close();
        return;
      }
      request.response.statusCode = 206;
      request.response.contentLength = to - from;
      if (dropCount > 0) {
        dropCount--;
        final socket = await request.response.detachSocket();
        socket.add(bytes.sublist(from, from + 100));
        await socket.flush();
        socket.destroy();
        return;
      }
      request.response.add(bytes.sublist(from, to));
      await request.response.close();
    });
  });

  tearDown(() => server.close(force: true));

  ChunkedAudioSource source({Future<Uri?> Function()? refresh}) => ChunkedAudioSource(
        uri('/a'),
        length: bytes.length,
        contentType: 'audio/webm',
        chunkSize: 1000,
        pace: Duration.zero,
        retryDelay: Duration.zero,
        refresh: refresh,
      );

  Future<List<int>> read(ChunkedAudioSource s, [int? start, int? end]) async {
    final response = await s.request(start, end);
    final data = (await response.stream.toList()).expand((e) => e).toList();
    expect(data.length, response.contentLength);
    return data;
  }

  test('mengunduh per potongan dengan Range terbatas', () async {
    expect(await read(source()), bytes);
    expect(ranges, ['bytes=0-999', 'bytes=1000-1999', 'bytes=2000-2499']);
  });

  test('seek memulai dari byte yang diminta', () async {
    expect(await read(source(), 1200), bytes.sublist(1200));
    expect(await read(source(), 10, 20), bytes.sublist(10, 20));
  });

  test('403 di tengah lagu: pakai link baru dan lanjut', () async {
    rejectFrom['/a'] = 1000;
    var refreshed = 0;
    final s = source(refresh: () async {
      refreshed++;
      return uri('/b');
    });
    expect(await read(s), bytes);
    expect(refreshed, 1);
  });

  test('403 terus-menerus berakhir dengan error, tidak berulang selamanya', () async {
    rejectFrom['/a'] = 0;
    final s = source(refresh: () async => uri('/a'));
    await expectLater(read(s), throwsA(isA<Exception>()));
    expect(ranges.length, 4);
  });

  test('koneksi putus: lanjut dari byte terakhir tanpa data ganda', () async {
    dropCount = 2;
    expect(await read(source()), bytes);
  });
}
