import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lagu/models/play_entry.dart';
import 'package:lagu/models/song.dart';
import 'package:lagu/services/backup.dart';
import 'package:lagu/services/listening_stats.dart';
import 'package:lagu/services/quiz.dart';
import 'package:lagu/services/song_text.dart';
import 'package:lagu/services/year_stats.dart';

Song song(String id, {String? title, String artist = 'Artis', int duration = 200}) =>
    Song(videoId: id, title: title ?? 'Judul $id', artist: artist, durationSec: duration);

void main() {
  group('tidyVideoSong', () {
    (String, String) tidy(String title, String artist) {
      final s = tidyVideoSong(song('x', title: title, artist: artist));
      return (s.title, s.artist);
    }

    test('judul video jadi judul lagu', () {
      expect(tidy('TULUS - Monokrom (Official Music Video)', 'Tulus'), ('Monokrom', 'Tulus'));
      expect(tidy('Sheila On 7 - Sephia (Official Lyric Video)', 'Sony Music Entertainment'),
          ('Sephia', 'Sheila On 7'));
      expect(tidy("My Chemical Romance - I Don't Love You [Official Music Video] [HD]", 'x'),
          ("I Don't Love You", 'My Chemical Romance'));
    });

    test('nama channel dirapikan, judul biasa tidak berubah', () {
      expect(tidy('Kita', 'Sheila on 7 Tv'), ('Kita', 'Sheila on 7'));
      expect(tidy('Separuh Aku', 'NOAH OFFICIAL'), ('Separuh Aku', 'NOAH'));
      expect(tidy('Cinta Dan Rahasia (feat. Glenn Fredly)', 'YURA YUNITA'),
          ('Cinta Dan Rahasia (feat. Glenn Fredly)', 'YURA YUNITA'));
      expect(tidy('1000 Tahun Lamanya', 'Tulus'), ('1000 Tahun Lamanya', 'Tulus'));
    });
  });

  test('radio membuang lagu yang sama, versi lain, dan kompilasi panjang', () {
    final picked = pickRadioSongs([
      song('a'),
      song('b', title: 'Yellow (Live)'),
      song('c', title: 'Fix You'),
      song('d', title: 'FIX YOU (Acoustic)'),
      song('e', title: 'Full Album', duration: 3600),
      song('f', title: 'Iris'),
    ], [song('a'), song('z', title: 'Yellow')]);
    expect(picked.map((s) => s.videoId), ['c', 'f']);
  });

  group('YearStats', () {
    test('menghitung dan tetap sama setelah disimpan', () {
      final y = YearStats(2026)
        ..addPlay(song('a', artist: 'Tulus'), DateTime(2026, 3, 1, 23))
        ..addPlay(song('a', artist: 'Tulus'), DateTime(2026, 3, 2, 23))
        ..addPlay(song('b', artist: 'Noah'), DateTime(2026, 5, 2, 8))
        ..addListened(600);
      for (final r in [
        y.recap(now: DateTime(2026, 6)),
        YearStats.decodeAll(YearStats.encodeAll({2026: y}))[2026]!
            .recap(now: DateTime(2026, 6)),
      ]) {
        expect(r.period, 'Tahun 2026');
        expect(r.totalPlays, 3);
        expect(r.totalMinutes, 10);
        expect(r.topSongs.first.song.videoId, 'a');
        expect(r.topArtists.first.name, 'Tulus');
        expect(r.busiestMonth, 3);
        expect(r.peakHour, 23);
      }
    });

    test('jumlah lagu dibatasi, yang paling sering diputar tidak hilang', () {
      final y = YearStats(2026);
      for (var i = 0; i < 5; i++) {
        y.addPlay(song('favorit'), DateTime(2026, 1, 1));
      }
      for (var i = 0; i < 2000; i++) {
        y.addPlay(song('s$i'), DateTime(2026, 2, 1, 0, 0, i));
      }
      final r = y.recap();
      expect(r.uniqueSongs, lessThanOrEqualTo(600));
      expect(r.topSongs.first.song.videoId, 'favorit');
      expect(r.totalPlays, 2005);
    });

    test('dihitung dari log lama, dipisah per tahun', () {
      final years = YearStats.fromLog([
        PlayEvent('a', DateTime(2025, 12, 31, 23, 58), 200),
        PlayEvent('a', DateTime(2026, 1, 1, 0, 0), 200),
      ], {'a': song('a')});
      expect(years.keys, [2025, 2026]);
      expect(years[2025]!.seconds, 120);
    });
  });

  group('cadangan', () {
    LibraryData data({List<Song> fav = const [], Map<String, List<Song>> lists = const {}}) {
      final t = DateTime(2026, 5, 1, 10);
      return LibraryData(
        favorites: fav,
        playlists: lists,
        history: [for (final s in fav) PlayEntry(song: s, count: 2, lastPlayed: t)],
        playLog: [for (final s in fav) PlayEvent(s.key, t, 200)],
        years: {2026: YearStats(2026)..addPlay(song('a'), t)},
      );
    }

    test('simpan lalu pulihkan ke HP kosong', () {
      final original = data(fav: [song('a'), song('b')], lists: {'Galau': [song('c')]});
      final restored = data().merge(LibraryData.decode(original.encode()));
      expect(restored.favorites, original.favorites);
      expect(restored.playlists, original.playlists);
      expect(restored.history.length, 2);
      expect(restored.playLog.length, 2);
    });

    test('memulihkan tidak menghapus dan tidak menggandakan', () {
      final mine = data(fav: [song('a')], lists: {'Galau': [song('c')]});
      final backup = data(fav: [song('a'), song('b')], lists: {'Galau': [song('c'), song('d')]});
      final once = mine.merge(backup);
      final twice = once.merge(backup);
      for (final r in [once, twice]) {
        expect(r.favorites, [song('a'), song('b')]);
        expect(r.playlists['Galau'], [song('c'), song('d')]);
        expect(r.playLog.length, 2);
        expect(r.history.firstWhere((e) => e.song == song('a')).count, 2);
        expect(r.years[2026]!.plays, 1);
      }
    });

    test('file lain ditolak dengan pesan jelas', () {
      for (final text in ['halo', '{}', '[1]', '{"app":"ArchiveMusic","favorites":"x"}']) {
        expect(() => LibraryData.decode(text), throwsFormatException, reason: text);
      }
    });
  });

  group('Tebak Lagu', () {
    test('tiap soal punya 4 pilihan berbeda termasuk jawabannya', () {
      final quiz = Quiz.create([for (var i = 0; i < 30; i++) song('s$i')], Random(1))!;
      expect(quiz.questions.length, 10);
      expect(quiz.questions.map((q) => q.answer).toSet().length, 10);
      for (final q in quiz.questions) {
        expect(q.options.toSet().length, 4);
        expect(q.options, contains(q.answer));
      }
    });

    test('lagu kurang dari 4: tidak bisa main', () {
      expect(Quiz.create([song('a'), song('b'), song('c')], Random(1)), isNull);
    });

    test('makin cepat makin besar poinnya', () {
      const limit = Duration(seconds: 12);
      expect(Quiz.score(Duration.zero, limit), 100);
      expect(Quiz.score(limit, limit), 50);
    });
  });
}
