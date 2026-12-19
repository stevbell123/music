// ignore_for_file: avoid_print, depend_on_referenced_packages
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lagu/models/equalizer_settings.dart';
import 'package:lagu/player/desktop_audio_filter.dart';
import 'package:media_kit/media_kit.dart';

/// Uji equalizer dengan libmpv asli. Dilewati kecuali ARCHIVEMUSIC_LIVE_MPV
/// berisi path libmpv-2.dll (ada di ZIP versi PC).
void main() {
  final libmpv = Platform.environment['ARCHIVEMUSIC_LIVE_MPV'];

  File wav(Directory dir) {
    const rate = 22050;
    final samples = <int>[];
    void tone(double s) {
      for (var i = 0; i < rate * s; i++) {
        samples.add((sin(2 * pi * 440 * i / rate) * 12000).round());
      }
    }

    tone(2);
    samples.addAll(List.filled(rate * 5, 0));
    tone(2);
    final data = ByteData(44 + samples.length * 2);
    void str(int o, String s) {
      for (var i = 0; i < s.length; i++) {
        data.setUint8(o + i, s.codeUnitAt(i));
      }
    }

    str(0, 'RIFF');
    data.setUint32(4, 36 + samples.length * 2, Endian.little);
    str(8, 'WAVEfmt ');
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little);
    data.setUint16(22, 1, Endian.little);
    data.setUint32(24, rate, Endian.little);
    data.setUint32(28, rate * 2, Endian.little);
    data.setUint16(32, 2, Endian.little);
    data.setUint16(34, 16, Endian.little);
    str(36, 'data');
    data.setUint32(40, samples.length * 2, Endian.little);
    for (var i = 0; i < samples.length; i++) {
      data.setInt16(44 + i * 2, samples[i], Endian.little);
    }
    return File('${dir.path}/uji.wav')..writeAsBytesSync(data.buffer.asUint8List());
  }

  Future<(Duration, List<String>)> play(String filter) async {
    final dir = await Directory.systemTemp.createTemp('am_af_');
    final file = wav(dir);
    final player = Player(configuration: const PlayerConfiguration(logLevel: MPVLogLevel.warn));
    final logs = <String>[];
    final sub = player.stream.log.listen((l) => logs.add('${l.prefix}: ${l.text}'.trim()));
    final done = Completer<void>();
    final csub = player.stream.completed.listen((c) {
      if (c && !done.isCompleted) done.complete();
    });
    await (player.platform as NativePlayer).setProperty('volume', '0');
    await (player.platform as NativePlayer).setProperty('af', filter);
    final watch = Stopwatch()..start();
    await player.open(Media(file.path));
    try {
      await done.future.timeout(const Duration(seconds: 15));
    } on TimeoutException {
      print('TIMEOUT pos=${player.state.position} logs=$logs');
      rethrow;
    }
    watch.stop();
    await sub.cancel();
    await csub.cancel();
    await player.dispose();
    await dir.delete(recursive: true);
    return (watch.elapsed, logs);
  }

  if (libmpv == null) {
    test('libmpv asli (set ARCHIVEMUSIC_LIVE_MPV)', () {}, skip: true);
    return;
  }
  setUpAll(() => MediaKit.ensureInitialized(libmpv: libmpv));

  test('tanpa filter: diputar penuh (~9 dtk)', () async {
    final (t, logs) = await play('');
    print('tanpa filter: ${t.inMilliseconds} ms $logs');
    expect(t.inMilliseconds, greaterThan(8000));
  });

  test('equalizer + bass: jalan tanpa error filter', () async {
    final f = buildDesktopAudioFilter(
        const EqualizerSettings(enabled: true, gains: [6, 4, 0, -3, 5], bass: 0.5));
    final (t, logs) = await play(f);
    print('eq: ${t.inMilliseconds} ms $logs');
    expect(logs.where((l) => l.contains('lavfi') || l.contains('filter')), isEmpty);
    expect(t.inMilliseconds, greaterThan(8000));
  });
}
