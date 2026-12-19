import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lagu/models/play_entry.dart';
import 'package:lagu/models/song.dart';
import 'package:lagu/services/backup.dart';
import 'package:lagu/services/pc_link.dart';

LibraryData lib(List<Song> favs, {Map<String, List<Song>> lists = const {}}) => LibraryData(
    favorites: favs, playlists: lists, history: const <PlayEntry>[], playLog: const [], years: const {});

class FakeHost implements LinkHost {
  LibraryData data = lib(const [Song(title: 'Di PC', artist: 'A', videoId: 'pc1')]);
  final commands = <String>[];
  bool playing = false;

  @override
  String exportLibrary() => data.withoutLocalSongs().encode();

  @override
  Future<String> mergeLibrary(String json) async {
    data = data.merge(LibraryData.decode(json));
    return exportLibrary();
  }

  @override
  RemoteState remoteState() => RemoteState(
      title: 'Lagu', artist: 'Artis', playing: playing, duration: const Duration(minutes: 3));

  @override
  Future<void> remoteCommand(String command, Map<String, dynamic> args) async {
    commands.add(args['ms'] == null ? command : '$command ${args['ms']}');
    if (command == 'toggle') playing = !playing;
  }
}

void main() {
  late FakeHost host;
  late PcLinkServer server;
  late PcPairing pairing;

  setUp(() async {
    host = FakeHost();
    server = PcLinkServer(host: host, code: 'K7QM2ZXP', deviceName: 'PC-UJI');
    await server.start(port: 0, address: InternetAddress.loopbackIPv4);
    pairing = PcPairing(host: '127.0.0.1', port: server.port!, code: 'K7QM2ZXP');
  });
  tearDown(() => server.stop());

  test('kode: format, ketikan, acak tanpa huruf mirip', () {
    expect(formatPairCode('K7QM2ZXP'), 'K7QM-2ZXP');
    expect(normalizePairCode(' k7qm-2zxp '), 'K7QM2ZXP');
    final code = newPairCode(Random(1));
    expect(code, hasLength(8));
    expect(code, isNot(matches(RegExp('[01OIL]'))));
  });

  test('pasangan dari tautan QR dan dari ketikan', () {
    final p = PcPairing.fromUri(Uri.parse('archivemusic://pair?h=192.168.1.5:47300&p=47300&k=K7QM2ZXP&n=PC'))!;
    expect((p.host, p.port, p.code), ('192.168.1.5', 47300, 'K7QM2ZXP'));
    final m = PcPairing.fromInput('192.168.1.5', 'k7qm-2zxp')!;
    expect((m.host, m.port, m.code), ('192.168.1.5', pcLinkDefaultPort, 'K7QM2ZXP'));
    expect(PcPairing.fromInput('192.168.1.5:5000', 'K7QM2ZXP')!.port, 5000);
    expect(PcPairing.fromInput('192.168.1.5', 'pendek'), isNull);
  });

  test('info dengan kode benar; kode salah ditolak', () async {
    final ok = PcLinkClient(pairing);
    expect(await ok.info(), 'PC-UJI');
    ok.close();
    final bad = PcLinkClient(PcPairing(host: '127.0.0.1', port: server.port!, code: 'AAAAAAAA'));
    await expectLater(bad.info(), throwsA(isA<PcLinkException>()));
    bad.close();
  });

  test('sinkron dua arah: gabungan, tanpa file lokal, diulang tidak dobel', () async {
    final phone = lib([
      const Song(title: 'Di HP', artist: 'B', videoId: 'hp1'),
      const Song(title: 'File', artist: 'C', videoId: 'file:C:/x.mp3'),
    ], lists: {
      'Jalan': [const Song(title: 'Di HP', artist: 'B', videoId: 'hp1')]
    });
    final client = PcLinkClient(pairing);
    final merged = LibraryData.decode(await client.sync(phone.withoutLocalSongs().encode()));
    expect(merged.favorites.map((s) => s.videoId), containsAll(['pc1', 'hp1']));
    expect(merged.favorites.any((s) => s.isLocal), isFalse);
    expect(host.data.playlists['Jalan'], hasLength(1));
    await client.sync(phone.withoutLocalSongs().encode());
    expect(host.data.favorites, hasLength(2));
    expect(server.lastSync.value, startsWith('HP · '));
    client.close();
  });

  test('remote: status dan perintah', () async {
    final client = PcLinkClient(pairing);
    final s = await client.state();
    expect((s.title, s.playing, s.duration), ('Lagu', false, const Duration(minutes: 3)));
    expect((await client.command('toggle')).playing, isTrue);
    await client.command('seek', {'ms': 61000});
    await client.playOnPc(const Song(title: 'X', artist: 'Y', videoId: 'v'));
    expect(host.commands, ['toggle', 'seek 61000', 'play']);
    client.close();
  });

  test('halaman QR berisi tautan ke aplikasi', () async {
    final http = HttpClient();
    final req = await http.getUrl(Uri.parse('http://127.0.0.1:${server.port}/hubungkan?k=K7QM2ZXP'));
    final res = await req.close();
    final html = await utf8.decodeStream(res);
    expect(res.statusCode, 200);
    expect(html, contains('archivemusic://pair?h=127.0.0.1&amp;p=${server.port}&amp;k=K7QM2ZXP'));
    expect(html, contains('K7QM-2ZXP'));
    http.close();
  });

  test('tebak kode berulang diblokir sementara', () async {
    final bad = PcLinkClient(PcPairing(host: '127.0.0.1', port: server.port!, code: 'AAAAAAAA'));
    for (var i = 0; i < 20; i++) {
      await bad.info().catchError((_) => '');
    }
    final ok = PcLinkClient(pairing);
    await expectLater(
        ok.info(), throwsA(predicate((e) => '$e'.contains('Terlalu banyak'))));
    bad.close();
    ok.close();
  });
}
