import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lagu/models/song.dart';
import 'package:lagu/player/cache_writer.dart';
import 'package:lagu/player/chunked_audio_source.dart';
import 'package:lagu/services/offline_store.dart';
import 'package:lagu/services/youtube_source.dart';

/// Sumber palsu: link menunjuk ke server lokal.
class _FakeSource extends YoutubeSource {
  _FakeSource(this.port, this.length);
  final int port;
  final int length;
  bool metered = false;
  int resolved = 0;

  @override
  Future<bool> isMetered() async => metered;

  @override
  Future<ResolvedStream> resolve(Song song, AudioQuality quality, {bool urgent = false}) async {
    resolved++;
    return ResolvedStream(
      url: 'http://127.0.0.1:$port/${song.videoId}',
      headers: const {},
      bitrateKbps: 70,
      format: 'opus',
      mimeType: 'audio/webm',
      contentLength: length,
      song: song,
    );
  }
}

void main() {
  final bytes = List<int>.generate(2500, (i) => i % 251);
  late HttpServer server;
  late Directory temp;
  late _FakeSource source;

  Song song(String id) => Song(videoId: id, title: 'Judul $id', artist: 'Artis');
  AppDirs dirs() => AppDirs(
      files: '${temp.path}/files',
      noBackup: '${temp.path}/noBackup',
      cache: '${temp.path}/cache');
  Future<OfflineStore> open() async {
    final store = OfflineStore(source,
        qualityFor: () async => AudioQuality.balanced, locate: (s) async => s);
    await store.init(dirs());
    return store;
  }

  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 1500 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(done(), isTrue);
  }

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('archivemusic');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      if (request.uri.path.contains('rusak')) {
        request.response.statusCode = 403;
      } else {
        final m =
            RegExp(r'bytes=(\d+)-(\d+)').firstMatch(request.headers.value('range')!)!;
        request.response.statusCode = 206;
        request.response.add(bytes.sublist(int.parse(m[1]!), int.parse(m[2]!) + 1));
      }
      await request.response.close();
    });
    source = _FakeSource(server.port, bytes.length);
  });

  tearDown(() async {
    await server.close(force: true);
    await temp.delete(recursive: true).catchError((_) => temp);
  });

  group('CacheWriter', () {
    test('selesai walau potongan datang acak dan bertumpuk', () {
      var done = 0;
      final file = File('${temp.path}/a');
      final w = CacheWriter(file, bytes.length, onComplete: () => done++);
      w.write(0, bytes.sublist(0, 100));
      w.write(2000, bytes.sublist(2000));
      w.write(50, bytes.sublist(50, 1500));
      expect(w.isComplete, isFalse);
      w.write(1400, bytes.sublist(1400, 2100));
      expect(done, 1);
      expect(file.readAsBytesSync(), bytes);
    });

    test('yang belum lengkap dihapus', () {
      final file = File('${temp.path}/a');
      CacheWriter(file, bytes.length)
        ..write(0, bytes.sublist(0, 100))
        ..discard();
      expect(file.existsSync(), isFalse);
    });
  });

  test('lagu yang selesai diputar masuk cache dan bertahan setelah dibuka ulang', () async {
    final store = await open();
    final stream = await source.resolve(song('a'), AudioQuality.balanced);
    final audio = ChunkedAudioSource(Uri.parse(stream.url),
        length: stream.contentLength,
        contentType: stream.mimeType,
        chunkSize: 1000,
        pace: Duration.zero,
        cache: store.cacheWriterFor(stream, AudioQuality.balanced, stream.info));
    await (await audio.request()).stream.drain<void>();
    await until(() => store.cacheBytes == bytes.length);
    final index = File('${temp.path}/noBackup/offline.json');
    await until(() => index.existsSync() && index.readAsStringSync().contains('"a"'));

    final again = await open();
    final entry = again.entryFor(song('a'))!;
    expect(File(entry.path).readAsBytesSync(), bytes);
    expect(entry.downloaded, isFalse);
    expect(entry.info, 'opus · 70 kbps');

    await again.clearCache();
    expect(again.entryFor(song('a')), isNull);
  });

  test('cache melebihi batas: yang paling lama tidak diputar dihapus', () async {
    final store = await open();
    await store.setCacheLimit(bytes.length * 2);
    for (final id in ['a', 'b', 'c']) {
      final stream = await source.resolve(song(id), AudioQuality.balanced);
      store.cacheWriterFor(stream, AudioQuality.balanced, '')!.write(0, bytes);
      await until(() => store.entryFor(song(id)) != null);
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    await until(() => store.cacheBytes == bytes.length * 2);
    expect(store.entryFor(song('a')), isNull);
    expect(store.entryFor(song('c')), isNotNull);
  });

  test('unduh: berhasil, yang gagal ditandai, dan unduhan tidak kena pembersihan', () async {
    final store = await open();
    expect(store.download([song('a'), song('rusak'), song('b'), song('a')]), 3);
    await until(() => store.pendingCount == 0);
    expect(store.downloadCount, 2);
    expect(store.failedCount, 1);
    expect(File(store.entryFor(song('b'))!.path).readAsBytesSync(), bytes);

    await store.setCacheLimit(0);
    await store.clearCache();
    expect(store.downloadCount, 2);

    await store.remove(song('a'));
    expect(store.isDownloaded(song('a')), isFalse);
  }, timeout: const Timeout(Duration(seconds: 60)));

  test('lagu yang sudah di cache diunduh tanpa kuota', () async {
    final store = await open();
    final stream = await source.resolve(song('a'), AudioQuality.balanced);
    store.cacheWriterFor(stream, AudioQuality.balanced, stream.info)!.write(0, bytes);
    await until(() => store.entryFor(song('a')) != null);
    final before = source.resolved;
    store.download([song('a')]);
    await until(() => store.isDownloaded(song('a')));
    expect(source.resolved, before);
    expect(store.cacheBytes, 0);
    expect(File(store.entryFor(song('a'))!.path).readAsBytesSync(), bytes);
  });

  test('unduhan terputus dilanjutkan, tapi menunggu kalau pakai data seluler', () async {
    final index = File('${temp.path}/noBackup/offline.json');
    await index.create(recursive: true);
    await index.writeAsString(
        '{"entries":[],"pending":[{"title":"Judul a","artist":"Artis","videoId":"a"}]}');
    source.metered = true;
    final store = await open();
    expect(store.isWaiting, isTrue);
    expect(store.downloadCount, 0);
    store.resume();
    await until(() => store.downloadCount == 1);
  });

  group('Unduh pintar', () {
    test('mengunduh, menghapus yang tidak dipilih lagi, unduhan biasa aman', () async {
      final store = await open();
      store.download([song('manual')]);
      await until(() => store.isDownloaded(song('manual')));
      await store.setSmartLimit(1000000);

      await store.syncSmart([song('a'), song('b'), song('manual')], allowDownload: true);
      await until(() => store.pendingCount == 0);
      expect(store.smartCount, 2);
      expect(store.isSmart(song('manual')), isFalse);

      // "b" tidak dipilih lagi: dihapus. Unduhan biasa tetap.
      await store.syncSmart([song('a')], allowDownload: true);
      expect(store.isDownloaded(song('b')), isFalse);
      expect(store.isDownloaded(song('manual')), isTrue);

      // Dihapus sendiri oleh pengguna: masuk daftar lewati.
      await store.remove(song('a'));
      expect(store.smartSkip, contains('a'));

      // Diunduh manual: bukan lagi unduhan pintar dan tidak dilewati.
      store.download([song('a')]);
      expect(store.smartSkip, isNot(contains('a')));

      // Bertahan setelah aplikasi dibuka ulang (tunggu indeks selesai ditulis).
      final index = File('${temp.path}/noBackup/offline.json');
      bool saved() {
        try {
          return index.readAsStringSync().contains('/a.webm');
        } on FileSystemException {
          return false; // Sedang diganti file baru.
        }
      }

      await until(() => store.isDownloaded(song('a')) && saved());
      final again = await open();
      expect(again.smartLimit, 1000000);
      expect(again.isDownloaded(song('a')), isTrue);
      expect(again.isSmart(song('a')), isFalse);

      // Dimatikan: unduhan pintar dihapus semua.
      await again.syncSmart([song('c')], allowDownload: true);
      await until(() => again.pendingCount == 0);
      await again.setSmartLimit(0);
      expect(again.smartCount, 0);
      expect(again.isDownloaded(song('c')), isFalse);
      expect(again.isDownloaded(song('manual')), isTrue);
    }, timeout: const Timeout(Duration(seconds: 60)));

    test('tidak mengunduh pakai data seluler', () async {
      final store = await open();
      await store.setSmartLimit(1000000);
      source.metered = true;
      store.download([song('a')], smart: true);
      await until(() => store.pendingCount == 0);
      expect(store.isDownloaded(song('a')), isFalse);
      expect(store.failedCount, 0);
    });
  });
}
