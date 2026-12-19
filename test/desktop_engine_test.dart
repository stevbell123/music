import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lagu/services/desktop_engine.dart';

/// Proses palsu yang meniru mesin Java: membaca perintah JSON dari stdin
/// dan membalas lewat stdout.
class _FakeEngine implements Process {
  _FakeEngine(this.respond) {
    _input.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
      final request = jsonDecode(line) as Map<String, dynamic>;
      requests.add(request);
      final reply = respond(request);
      if (reply != null) _output.add(utf8.encode('${jsonEncode(reply)}\n'));
    });
  }

  final Map<String, dynamic>? Function(Map<String, dynamic> request) respond;
  final requests = <Map<String, dynamic>>[];
  final _input = StreamController<List<int>>();
  final _output = StreamController<List<int>>();
  final _exit = Completer<int>();
  bool killed = false;

  late final IOSink _stdin = IOSink(_input);

  void crash() {
    _output.close();
    _exit.complete(1);
  }

  @override
  IOSink get stdin => _stdin;
  @override
  Stream<List<int>> get stdout => _output.stream;
  @override
  Stream<List<int>> get stderr => const Stream.empty();
  @override
  Future<int> get exitCode => _exit.future;
  @override
  int get pid => 1;
  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    killed = true;
    if (!_exit.isCompleted) _exit.complete(0);
    return true;
  }
}

void main() {
  late List<_FakeEngine> started;
  Map<String, dynamic>? Function(Map<String, dynamic>) responder = (r) => null;

  DesktopEngine engine({Duration idle = const Duration(minutes: 3)}) =>
      DesktopEngine(() async {
        final p = _FakeEngine((r) => responder(r));
        started.add(p);
        return p;
      }, idleTimeout: idle);

  setUp(() {
    started = [];
    responder = (r) => {'id': r['id'], 'result': '${r['method']}:${r['args']['query']}'};
  });

  test('perintah dikirim sebagai JSON dan balasannya diterima', () async {
    final e = engine();
    expect(await e.call('search', {'query': 'tulus'}), 'search:tulus');
    expect(started.single.requests.single, {
      'id': 1,
      'method': 'search',
      'args': {'query': 'tulus'},
    });
    e.stop();
  });

  test('beberapa perintah sekaligus memakai satu Java', () async {
    final e = engine();
    final results = await Future.wait([
      e.call('search', {'query': 'a'}),
      e.call('search', {'query': 'b'}),
      e.call('search', {'query': 'c'}),
    ]);
    expect(results, ['search:a', 'search:b', 'search:c']);
    expect(started.length, 1);
    e.stop();
  });

  test('error dari mesin menjadi EngineException', () async {
    responder = (r) => {'id': r['id'], 'error': 'ExtractionException: diblokir'};
    final e = engine();
    await expectLater(
        e.call('stream', {'query': 'x'}),
        throwsA(isA<EngineException>()
            .having((x) => x.message, 'message', contains('diblokir'))));
    e.stop();
  });

  test('Java mati di tengah jalan: perintah gagal, berikutnya menyalakan ulang', () async {
    responder = (r) => null; // tidak pernah dibalas
    final e = engine();
    final pending = e.call('search', {'query': 'a'});
    await Future<void>.delayed(Duration.zero);
    started.single.crash();
    await expectLater(pending, throwsA(isA<EngineException>()));
    expect(e.isRunning, isFalse);

    responder = (r) => {'id': r['id'], 'result': 'ok'};
    expect(await e.call('ping'), 'ok');
    expect(started.length, 2);
    e.stop();
  });

  test('dimatikan sendiri saat tidak dipakai, lalu hidup lagi saat dibutuhkan', () async {
    final e = engine(idle: const Duration(milliseconds: 50));
    await e.call('search', {'query': 'a'});
    expect(e.isRunning, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(e.isRunning, isFalse);
    expect(started.single.killed, isTrue);

    await e.call('search', {'query': 'b'});
    expect(started.length, 2);
    e.stop();
  });

  test('tidak dimatikan selama masih ada perintah yang ditunggu', () async {
    responder = (r) => null;
    final e = engine(idle: const Duration(milliseconds: 30));
    final slow = e.call('search', {'query': 'lama'});
    await e.call('ping').timeout(const Duration(milliseconds: 10), onTimeout: () => null);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(e.isRunning, isTrue);
    e.stop();
    await expectLater(slow, throwsA(isA<EngineException>()));
  });

  test('Java tidak ditemukan: pesan yang jelas', () async {
    final e = DesktopEngine(() => throw const ProcessException('javaw.exe', [], 'tidak ada'));
    await expectLater(
        e.call('ping'),
        throwsA(isA<EngineException>()
            .having((x) => x.message, 'message', contains('tidak bisa dijalankan'))));
  });
}
