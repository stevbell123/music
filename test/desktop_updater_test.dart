import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lagu/services/desktop_updater.dart';
import 'package:lagu/services/update_service.dart';

void main() {
  late Directory root;
  setUp(() async => root = await Directory.systemTemp.createTemp('am_update_'));
  tearDown(() async {
    try {
      await root.delete(recursive: true);
    } catch (_) {}
  });

  test('folder yang bisa ditulis boleh update sendiri', () async {
    final u = DesktopUpdater(appDir: root.path, workDir: '${root.path}/w');
    expect(await u.canSelfUpdate(), isTrue);
    expect(await u.canSelfUpdate(),
        isTrue); // file uji dihapus, jadi bisa diulang
    expect(root.listSync(), isEmpty);
  });

  test('unduhan: progres, ukuran dicek, file .part diganti', () async {
    final server = await HttpServer.bind('127.0.0.1', 0);
    final body = List<int>.generate(300000, (i) => i % 251);
    server.listen((req) {
      req.response.contentLength = body.length;
      req.response.add(body);
      req.response.close();
    });
    addTearDown(() => server.close(force: true));
    final u = DesktopUpdater(appDir: root.path, workDir: '${root.path}/w');
    final progress = <double?>[];
    final path = await u.download(
      UpdateInfo(
          version: 'v1.0.99',
          buildNumber: 99,
          downloadUrl: 'http://127.0.0.1:${server.port}/a.zip',
          notes: ''),
      onProgress: progress.add,
    );
    expect(await File(path).readAsBytes(), body);
    expect(progress.last, 1.0);
    expect(File('$path.part').existsSync(), isFalse);
  });

  test('skrip pemasang menunggu aplikasi tutup, menimpa, lalu membuka lagi',
      () async {
    // Nama folder sengaja berisi spasi, & dan ' seperti folder pengguna.
    final app = Directory("${root.path}\\Aplikasi & Musik'ku")..createSync();
    File('${app.path}\\ArchiveMusic.exe').writeAsStringSync('lama');
    File('${app.path}\\lama-saja.txt').writeAsStringSync('tetap');
    final src = Directory('${root.path}\\src')..createSync();
    File('${src.path}\\ArchiveMusic.exe').writeAsStringSync('baru');
    Directory('${src.path}\\engine').createSync();
    File('${src.path}\\engine\\lib.jar').writeAsStringSync('mesin baru');

    final u = DesktopUpdater(appDir: app.path, workDir: '${root.path}\\w');
    Directory(u.workDir).createSync();
    final zip = await Process.run('powershell.exe', [
      '-NoProfile', '-Command',
      "Compress-Archive -Path '${src.path}\\*' -DestinationPath '${u.zipPath}'"
    ]);
    expect(zip.exitCode, 0, reason: '${zip.stderr}');

    // "Aplikasi" yang masih jalan beberapa detik, dan "exe" penanda.
    final running = await Process.start('ping', ['-n', '3', '127.0.0.1']);
    final marker = File('${root.path}\\dibuka.txt');
    final relaunch = File('${root.path}\\buka.cmd')
      ..writeAsStringSync('@echo dibuka> "${marker.path}"\r\n');

    final started = DateTime.now();
    await u.launchInstaller(appPid: running.pid, exePath: relaunch.path);
    for (var i = 0; i < 120 && !marker.existsSync(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    expect(marker.existsSync(), isTrue, reason: 'aplikasi tidak dibuka lagi');
    expect(DateTime.now().difference(started).inMilliseconds, greaterThan(1500),
        reason: 'harus menunggu aplikasi tertutup dulu');
    expect(File(u.logPath).readAsStringSync(), contains('OK'));
    expect(File('${app.path}\\ArchiveMusic.exe').readAsStringSync(), 'baru');
    expect(File('${app.path}\\engine\\lib.jar').readAsStringSync(), 'mesin baru');
    expect(File('${app.path}\\lama-saja.txt').readAsStringSync(), 'tetap');
    expect(File(u.zipPath).existsSync(), isFalse);
  }, skip: !Platform.isWindows, timeout: const Timeout(Duration(seconds: 60)));
}
