import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Error dari mesin PC (setara PlatformException di HP).
class EngineException implements Exception {
  final String message;
  const EngineException(this.message);
  @override
  String toString() => message;
}

/// Mesin NewPipe versi PC: program Java kecil (desktop_engine) yang dibawa
/// bersama aplikasi Windows. Dijalankan saat dibutuhkan dan dimatikan
/// setelah [idleTimeout] tidak dipakai, supaya tidak memakan RAM saat
/// hanya mendengarkan musik. Perintahnya sama dengan bridge Java di HP.
class DesktopEngine {
  DesktopEngine(this._start, {this.idleTimeout = const Duration(minutes: 3)});

  /// Mesin bawaan aplikasi Windows: folder `engine` di sebelah .exe,
  /// berisi runtime Java mini (`runtime`) dan `lib/*.jar`.
  factory DesktopEngine.windows() => DesktopEngine(() {
        final env = Platform.environment;
        final base = env['ARCHIVEMUSIC_ENGINE'] ??
            '${File(Platform.resolvedExecutable).parent.path}\\engine';
        // javaw: tanpa jendela konsol.
        final java = env['ARCHIVEMUSIC_JAVA'] ?? '$base\\runtime\\bin\\javaw.exe';
        return Process.start(java, [...jvmFlags, '-cp', '$base\\lib\\*', 'com.example.lagu.Engine']);
      });

  /// Setelan hemat RAM (diukur ±70 MB saat bekerja).
  static const jvmFlags = [
    '-Xmx40m',
    '-Xms8m',
    '-Xss512k',
    '-XX:+UseSerialGC',
    '-XX:TieredStopAtLevel=1',
    '-XX:CICompilerCount=1',
    '-XX:ReservedCodeCacheSize=16m',
    '-XX:MaxMetaspaceSize=64m',
    '-XX:MaxDirectMemorySize=8m',
    '-XX:-UsePerfData',
    '-Dfile.encoding=UTF-8',
  ];

  final Future<Process> Function() _start;
  final Duration idleTimeout;

  Process? _process;
  Future<Process>? _starting;
  final Map<int, Completer<Object?>> _pending = {};
  int _nextId = 0;
  Timer? _idle;

  /// True kalau Java sedang hidup.
  bool get isRunning => _process != null;

  Future<Object?> call(String method, [Map<String, Object?> args = const {}]) async {
    _idle?.cancel();
    final id = ++_nextId;
    final reply = Completer<Object?>();
    _pending[id] = reply;
    try {
      final process = await _ensureStarted();
      process.stdin.writeln(jsonEncode({'id': id, 'method': method, 'args': args}));
      return await reply.future;
    } finally {
      _pending.remove(id);
      _scheduleIdle();
    }
  }

  /// Nyalakan lebih awal supaya pencarian pertama tidak menunggu Java.
  Future<void> warmUp() async {
    try {
      await call('ping');
    } catch (_) {}
  }

  Future<Process> _ensureStarted() {
    final running = _process;
    if (running != null) return Future.value(running);
    return _starting ??= _spawn();
  }

  Future<Process> _spawn() async {
    try {
      final Process process;
      try {
        process = await _start();
      } on ProcessException catch (e) {
        throw EngineException('Mesin ArchiveMusic tidak bisa dijalankan: ${e.message}');
      }
      process.stdin.encoding = utf8;
      _process = process;
      process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(_onLine, onError: (_) {});
      process.stderr.drain<void>().catchError((_) {});
      process.exitCode.then((code) {
        if (_process != process) return;
        _process = null;
        _failAll('Mesin ArchiveMusic berhenti (kode $code). Coba lagi.');
      });
      return process;
    } finally {
      _starting = null;
    }
  }

  void _onLine(String line) {
    final Object? data;
    try {
      data = jsonDecode(line);
    } catch (_) {
      return;
    }
    if (data is! Map) return;
    final reply = _pending[(data['id'] as num?)?.toInt()];
    if (reply == null || reply.isCompleted) return;
    final error = data['error'];
    if (error != null) {
      reply.completeError(EngineException('$error'));
    } else {
      reply.complete(data['result']);
    }
  }

  void _failAll(String message) {
    for (final reply in _pending.values) {
      if (!reply.isCompleted) reply.completeError(EngineException(message));
    }
  }

  void _scheduleIdle() {
    _idle?.cancel();
    if (_pending.isNotEmpty) return;
    _idle = Timer(idleTimeout, stop);
  }

  /// Matikan Java. Akan dinyalakan lagi saat ada perintah berikutnya.
  void stop() {
    _idle?.cancel();
    final process = _process;
    _process = null;
    if (process == null) return;
    _failAll('Mesin ArchiveMusic dimatikan.');
    // Menutup stdin membuat mesin berhenti sendiri; kill sebagai cadangan.
    process.stdin.close().catchError((_) {});
    process.kill();
  }
}
