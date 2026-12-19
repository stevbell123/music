import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lagu/models/song.dart';
import 'package:lagu/services/local_files.dart';

/// Tag ID3v2.3 kecil berisi TIT2 & TPE1 (UTF-16 dengan BOM).
Uint8List id3(String title, String artist) {
  List<int> frame(String id, String text) {
    final body = <int>[1, 0xFF, 0xFE];
    for (final u in text.codeUnits) {
      body..add(u & 0xFF)..add(u >> 8);
    }
    final n = body.length;
    return [...ascii.encode(id), n >> 24, (n >> 16) & 0xFF, (n >> 8) & 0xFF, n & 0xFF, 0, 0, ...body];
  }

  final frames = [...frame('TIT2', title), ...frame('TPE1', artist), ...List.filled(20, 0)];
  final n = frames.length;
  return Uint8List.fromList([
    ...ascii.encode('ID3'), 3, 0, 0,
    (n >> 21) & 0x7F, (n >> 14) & 0x7F, (n >> 7) & 0x7F, n & 0x7F,
    ...frames, 0xFF, 0xFB, 0x90, 0x00, // awal frame MP3
  ]);
}

void main() {
  test('nama file jadi judul & artis', () {
    expect(songNameFromPath(r'C:\Musik\Tulus - Hati-Hati di Jalan.mp3'), ('Hati-Hati di Jalan', 'Tulus'));
    expect(songNameFromPath('/x/01 - Nadin Amizah - Bertaut.flac'), ('Bertaut', 'Nadin Amizah'));
    expect(songNameFromPath('/x/03. Rekaman_saya.m4a'), ('Rekaman saya', Song.localArtist));
    expect(songNameFromPath('/x/1990.mp3'), ('1990', Song.localArtist));
  });

  test('ekstensi audio', () {
    expect(isLocalAudioFile('a.MP3'), isTrue);
    expect(isLocalAudioFile('a.flac'), isTrue);
    expect(isLocalAudioFile('cover.jpg'), isFalse);
    expect(isLocalAudioFile('README'), isFalse);
  });

  test('folder: subfolder ikut, urut, tag ID3 dipakai, file lain diabaikan', () async {
    final dir = await Directory.systemTemp.createTemp('am_local_');
    addTearDown(() => dir.delete(recursive: true));
    File('${dir.path}/b - lagu dua.mp3').writeAsBytesSync([0xFF, 0xFB]);
    File('${dir.path}/cover.jpg').writeAsBytesSync([1]);
    Directory('${dir.path}/album').createSync();
    File('${dir.path}/album/a.mp3').writeAsBytesSync(id3('Judul Tag', 'Artis Tag'));

    final songs = await collectLocalSongs([dir.path]);
    expect(songs.map((s) => (s.title, s.artist)).toList(), [
      ('Judul Tag', 'Artis Tag'),
      ('lagu dua', 'b'),
    ]);
    expect(songs.every((s) => s.isLocal), isTrue);
    expect(songs.first.localPath, endsWith('a.mp3'));
    expect(Song.fromJson(songs.first.toJson()).isLocal, isTrue);
  });

  test('lagu YouTube bukan file lokal', () {
    const s = Song(title: 'x', artist: 'y', videoId: 'abc');
    expect(s.isLocal, isFalse);
    expect(s.localPath, isNull);
  });
}
