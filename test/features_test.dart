import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lagu/models/play_entry.dart';
import 'package:lagu/models/song.dart';
import 'package:lagu/player/player_controller.dart';
import 'package:lagu/services/artist_follow.dart';
import 'package:lagu/services/auto_playlists.dart';
import 'package:lagu/services/backup.dart';
import 'package:lagu/services/listening_stats.dart';
import 'package:lagu/services/youtube_source.dart';

Song song(String id, {String artist = 'Artis', int duration = 200}) =>
    Song(videoId: id, title: 'Judul $id', artist: artist, durationSec: duration);

PlayEntry entry(Song s, int count, DateTime last) =>
    PlayEntry(song: s, count: count, lastPlayed: last);

/// Sumber palsu untuk rilisan artis: isi [releases] bisa diganti per tes.
class _FakeReleases extends YoutubeSource {
  List<Object> items = [];
  int calls = 0;

  @override
  Future<(String?, List<Object>)> releases(String name, {String? channelUrl}) async {
    calls++;
    return (items.isEmpty ? null : 'https://youtube.com/channel/resmi', items);
  }
}

Album album(String id) => Album(title: 'Album $id', artist: 'Band', url: id);

void main() {
  final now = DateTime(2026, 12, 19, 8); // Sabtu pagi

  group('Playlist otomatis', () {
    test('lagu pagi diambil dari putaran di jam pagi', () {
      final morning = List.generate(5, (i) => song('p$i'));
      final night = List.generate(5, (i) => song('m$i'));
      final log = [
        for (final (i, s) in morning.indexed)
          for (var k = 0; k <= i; k++)
            PlayEvent(s.key, DateTime(2026, 12, 10 + k, 7), 200),
        for (final s in night) PlayEvent(s.key, DateTime(2026, 12, 12, 22), 200),
      ];
      final history = [...morning, ...night].map((s) => entry(s, 3, now)).toList();
      final p = AutoPlaylists(history: history, log: log, now: now).timeOfDay()!;
      expect(p.title, 'Lagu pagimu');
      // Paling sering di pagi hari lebih dulu; lagu malam tidak ikut.
      expect(p.songs.map((s) => s.videoId), ['p4', 'p3', 'p2', 'p1', 'p0']);
    });

    test('baru ditemukan: pertama diputar 14 hari terakhir saja', () {
      final fresh = List.generate(4, (i) => song('n$i'));
      final old = song('lama');
      final log = [
        PlayEvent(old.key, now.subtract(const Duration(days: 40)), 200),
        PlayEvent(old.key, now.subtract(const Duration(days: 2)), 200),
        for (final (i, s) in fresh.indexed)
          PlayEvent(s.key, now.subtract(Duration(days: 10 - i)), 200),
      ];
      final history = [
        entry(old, 2, now),
        for (final s in fresh) entry(s, 1, now),
        // Riwayat lebih banyak dari log: sudah diputar sebelum log tercatat.
        entry(song('sebelum-log'), 5, now),
      ];
      final log2 = [...log, PlayEvent('sebelum-log', now.subtract(const Duration(days: 1)), 200)];
      final p = AutoPlaylists(history: history, log: log2, now: now).newFinds()!;
      expect(p.songs.map((s) => s.videoId), ['n3', 'n2', 'n1', 'n0']);
    });

    test('lama tak diputar & paling sering', () {
      final history = [
        for (var i = 0; i < 5; i++) entry(song('r$i'), 10 - i, now.subtract(const Duration(days: 45))),
        entry(song('baru'), 20, now),
        entry(song('sekali'), 1, now),
      ];
      final auto = AutoPlaylists(history: history, log: const [], now: now);
      expect(auto.rediscover()!.songs.map((s) => s.videoId), ['r0', 'r1', 'r2', 'r3', 'r4']);
      final top = auto.mostPlayed()!.songs.map((s) => s.videoId).toList();
      expect(top.first, 'baru');
      expect(top, isNot(contains('sekali')));
    });

    test('playlist dengan lagu terlalu sedikit tidak ditampilkan', () {
      final history = [entry(song('a'), 5, now), entry(song('b'), 4, now)];
      expect(AutoPlaylists(history: history, log: const [], now: now).build(), isEmpty);
    });
  });

  group('Unduh pintar', () {
    test('favorit dulu, lalu tersering, sampai batas ukuran', () {
      final favs = [song('f1'), song('f2')];
      final top = [song('f1'), song('t1'), song('t2'), song('t3')];
      final picked = pickSmartDownloads(
        favorites: favs,
        top: top,
        limitBytes: 35,
        sizeOf: (s) => 10,
      );
      expect(picked.map((s) => s.videoId), ['f1', 'f2', 't1']);
    });

    test('lagu yang dihapus pengguna dilewati, lagu kecil tetap muat', () {
      final picked = pickSmartDownloads(
        favorites: [song('besar'), song('dihapus')],
        top: [song('kecil')],
        limitBytes: 20,
        skip: {'dihapus'},
        sizeOf: (s) => s.videoId == 'besar' ? 30 : 10,
      );
      expect(picked.map((s) => s.videoId), ['kecil']);
    });

    test('perkiraan ukuran dari durasi', () {
      // 200 detik x 132 kbps = 3,3 MB.
      expect(estimateSongBytes(song('x')), 3300000);
    });
  });

  group('Ratakan volume', () {
    test('lagu keras dikecilkan, lagu pelan dibiarkan', () {
      expect(PlayerController.gainFor(null), 1.0);
      expect(PlayerController.gainFor(-4), 1.0);
      expect(PlayerController.gainFor(6), closeTo(0.501, 0.001));
      expect(PlayerController.gainFor(40), 0.2);
    });
  });

  group('Artis yang diikuti', () {
    test('rilisan disimpan dan dibaca lagi', () {
      const album = Album(title: 'Album', artist: 'Band', url: 'u1', artUrl: 'a');
      final artist = FollowedArtist(
        name: 'Band',
        url: 'c',
        seen: {'u1'},
        latest: [
          Release('Band', album, foundAt: DateTime(2026, 12, 18)),
          Release('Band', song('s1', artist: 'Band')),
        ],
        checkedAt: DateTime(2026, 12, 18),
      );
      final back = FollowedArtist.fromJson(artist.toJson());
      expect(back.seen, {'u1'});
      expect(back.latest.length, 2);
      expect((back.latest[0].item as Album).url, 'u1');
      expect(back.latest[0].isNew(now), isTrue);
      expect(back.latest[1].item, song('s1'));
      expect(back.latest[1].isNew(now), isFalse);
    });

    test('rilisan lama tidak ditandai baru, rilisan berikutnya ditandai', () async {
      SharedPreferences.setMockInitialValues({});
      final source = _FakeReleases()..items = [album('a1'), album('a2')];
      final follows = FollowedArtists(source);
      await follows.follow('Band');
      await Future<void>.delayed(Duration.zero);
      await follows.refresh(force: true);
      expect(follows.artists.single.url, 'https://youtube.com/channel/resmi');
      expect(follows.newCount(), 0);
      expect(follows.feed().single.title, 'Album a1');

      source.items = [album('a3'), album('a1'), album('a2')];
      await follows.refresh(force: true);
      expect(follows.newCount(), 1);
      expect(follows.feed().first.title, 'Album a3');

      // Disimpan dan dibaca lagi.
      final again = FollowedArtists(source);
      await again.load();
      expect(again.newCount(), 1);
    });

    test('cek pertama kosong: rilisan yang muncul kemudian tidak dianggap baru', () async {
      SharedPreferences.setMockInitialValues({});
      final source = _FakeReleases();
      final follows = FollowedArtists(source);
      await follows.follow('Band');
      await Future<void>.delayed(Duration.zero);
      await follows.refresh(force: true);
      source.items = [album('a1'), album('a2')];
      await follows.refresh(force: true);
      expect(follows.newCount(), 0);
      expect(follows.feed().single.title, 'Album a1');
    });

    test('cadangan menggabungkan artis tanpa kembar', () {
      LibraryData data(List<Map<String, dynamic>> followed) => LibraryData(
          favorites: const [],
          playlists: const {},
          history: const [],
          playLog: const [],
          years: const {},
          followed: followed);
      final merged = data([
        {'name': 'Tulus'}
      ]).merge(LibraryData.decode(data([
        {'name': 'tulus'},
        {'name': 'Hindia', 'url': 'x'},
      ]).encode()));
      expect(merged.followed.map((a) => a['name']), ['Tulus', 'Hindia']);
    });
  });
}
