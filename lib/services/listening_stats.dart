import '../models/song.dart';

/// Satu kejadian putar di log.
class PlayEvent {
  final String key;
  final DateTime time;
  final int durationSec;
  const PlayEvent(this.key, this.time, this.durationSec);

  factory PlayEvent.fromJson(Map<String, dynamic> j) => PlayEvent(
        j['k'] as String,
        DateTime.fromMillisecondsSinceEpoch(((j['t'] as num?)?.toInt() ?? 0) * 1000),
        (j['d'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() =>
      {'k': key, 't': time.millisecondsSinceEpoch ~/ 1000, 'd': durationSec};
}

class TimeCapsule {
  final String title;
  final String subtitle;
  final List<Song> songs;
  const TimeCapsule(this.title, this.subtitle, this.songs);
}

class RankedSong {
  final Song song;
  final int plays;
  const RankedSong(this.song, this.plays);
}

class RankedArtist {
  final String name;
  final int plays;
  const RankedArtist(this.name, this.plays);
}

/// Rekap untuk satu periode (minggu ini atau satu tahun).
class Recap {
  /// Contoh: "Minggu ini" atau "Tahun 2026".
  final String period;
  final DateTime from;
  final DateTime to;
  final int totalMinutes;
  final int totalPlays;
  final int uniqueSongs;
  final List<RankedSong> topSongs;
  final List<RankedArtist> topArtists;

  /// Jam (0-23) paling sering mendengarkan.
  final int peakHour;
  final String persona;
  final String personaEmoji;

  /// Bulan (1-12) paling ramai, hanya untuk rekap tahunan.
  final int? busiestMonth;

  const Recap({
    required this.period,
    required this.from,
    required this.to,
    required this.totalMinutes,
    required this.totalPlays,
    required this.uniqueSongs,
    required this.topSongs,
    required this.topArtists,
    required this.peakHour,
    required this.persona,
    required this.personaEmoji,
    this.busiestMonth,
  });

  bool get isEmpty => totalPlays == 0;
}

/// Statistik dari log putar. Semua dihitung di HP.
class ListeningStats {
  ListeningStats(this.events, this.songsByKey);

  final List<PlayEvent> events;
  final Map<String, Song> songsByKey;

  /// Perkiraan lama mendengar tiap kejadian: durasi lagu, tapi tidak
  /// lebih dari jarak ke lagu berikutnya (kalau di-skip).
  int _listenedSec(int i) =>
      listenedSec(events[i], i + 1 < events.length ? events[i + 1].time : DateTime.now());

  static int listenedSec(PlayEvent e, DateTime nextTime) {
    final d = e.durationSec > 0 ? e.durationSec : 180;
    final gap = nextTime.difference(e.time).inSeconds;
    return gap <= 0 ? 0 : (gap < d ? gap : d);
  }

  /// "Tepat sebulan lalu kamu sering dengar ini". Kalau belum ada data
  /// sebulan, pakai seminggu lalu.
  TimeCapsule? timeCapsule({DateTime? now}) {
    now ??= DateTime.now();
    final windows = [
      (const Duration(days: 30), const Duration(days: 3), 'Sebulan lalu', 'Lagu yang menemanimu sebulan lalu'),
      (const Duration(days: 7), const Duration(days: 1), 'Seminggu lalu', 'Ingat lagu-lagu minggu lalu?'),
    ];
    for (final (ago, span, title, subtitle) in windows) {
      final center = now.subtract(ago);
      final from = center.subtract(span);
      final to = center.add(span);
      final counts = <String, int>{};
      for (final e in events) {
        if (e.time.isAfter(from) && e.time.isBefore(to)) {
          counts[e.key] = (counts[e.key] ?? 0) + 1;
        }
      }
      final ranked = counts.entries.where((e) => songsByKey.containsKey(e.key)).toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      if (ranked.length >= 3) {
        return TimeCapsule(
            title, subtitle, ranked.take(12).map((e) => songsByKey[e.key]!).toList());
      }
    }
    return null;
  }

  Recap weeklyRecap({DateTime? now}) {
    now ??= DateTime.now();
    final from = now.subtract(const Duration(days: 7));
    var seconds = 0;
    var plays = 0;
    final songCounts = <String, int>{};
    final artistCounts = <String, int>{};
    final hourCounts = List<int>.filled(24, 0);

    for (var i = 0; i < events.length; i++) {
      final e = events[i];
      if (e.time.isBefore(from)) continue;
      plays++;
      seconds += _listenedSec(i);
      songCounts[e.key] = (songCounts[e.key] ?? 0) + 1;
      hourCounts[e.time.hour]++;
      final artist = songsByKey[e.key]?.artist;
      if (artist != null && artist != 'Unknown') {
        artistCounts[artist] = (artistCounts[artist] ?? 0) + 1;
      }
    }

    final topSongs = songCounts.entries.where((e) => songsByKey.containsKey(e.key)).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final topArtists = artistCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    var peak = 0;
    for (var h = 1; h < 24; h++) {
      if (hourCounts[h] > hourCounts[peak]) peak = h;
    }
    final (persona, emoji) = personaFor(peak);

    return Recap(
      period: 'Minggu ini',
      from: from,
      to: now,
      totalMinutes: (seconds / 60).round(),
      totalPlays: plays,
      uniqueSongs: songCounts.length,
      topSongs: topSongs.take(5).map((e) => RankedSong(songsByKey[e.key]!, e.value)).toList(),
      topArtists: topArtists.take(3).map((e) => RankedArtist(e.key, e.value)).toList(),
      peakHour: peak,
      persona: persona,
      personaEmoji: emoji,
    );
  }

  static (String, String) personaFor(int hour) {
    if (hour >= 5 && hour < 10) return ('Si Pagi Ceria', '☀️');
    if (hour >= 10 && hour < 15) return ('Pejuang Siang', '🎯');
    if (hour >= 15 && hour < 18) return ('Penikmat Senja', '🌇');
    if (hour >= 18 && hour < 22) return ('Anak Malam', '🌙');
    return ('Burung Hantu', '🦉');
  }
}
