import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lagu/models/song.dart';
import 'package:lagu/services/desktop_engine.dart';
import 'package:lagu/services/youtube_source.dart';

/// Uji mesin PC sungguhan (Java + NewPipe + internet). Dilewati kecuali
/// ARCHIVEMUSIC_LIVE_JAVA (java.exe) dan ARCHIVEMUSIC_LIVE_CP (classpath)
/// di-set, jadi tidak jalan di CI.
void main() {
  final env = Platform.environment;
  final java = env['ARCHIVEMUSIC_LIVE_JAVA'];
  final cp = env['ARCHIVEMUSIC_LIVE_CP'];
  final skip = java == null || cp == null ? 'butuh Java & mesin lokal' : null;

  test('cari, saran, dan link audio lewat mesin PC', () async {
    final engine = DesktopEngine(() => Process.start(
        java!, [...DesktopEngine.jvmFlags, '-cp', cp!, 'com.example.lagu.Engine']));
    final source = YoutubeSource(engine: engine);
    final songs = await source.search('Tulus Monokrom');
    expect(songs, isNotEmpty);
    expect(await source.suggest('shape'), contains('shape of you'));
    final stream = await source.resolve(songs.first, AudioQuality.balanced);
    expect(stream.contentLength, greaterThan(100000));
    expect(stream.url, startsWith('https://'));
    expect(stream.song, isA<Song>());
    // ignore: avoid_print
    print('${songs.first.title}: ${stream.info}, loudness ${stream.loudnessDb}');
    engine.stop();
  }, skip: skip, timeout: const Timeout(Duration(seconds: 90)));
}
