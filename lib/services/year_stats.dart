import '../models/song.dart';
import 'listening_stats.dart';

class _SongCount {
  _SongCount(this.song, this.plays, this.last);
  Song song;
  int plays;
  DateTime last;
}

/// Ringkasan satu tahun untuk Rekap Tahunan. Yang disimpan hanya jumlahnya,
/// bukan tiap kejadian putar, jadi tetap kecil walau diputar ribuan kali.
class YearStats {
  YearStats(this.year);

  static const _maxSongs = 600;
  static const _keepSongs = 450;

  final int year;
  int plays = 0;
  int seconds = 0;
  final List<int> hours = List.filled(24, 0);
  final List<int> months = List.filled(12, 0);
  final Map<String, _SongCount> _songs = {};

  void addPlay(Song song, DateTime time) {
    plays++;
    hours[time.hour]++;
    months[time.month - 1]++;
    final count = _songs.putIfAbsent(song.key, () => _SongCount(song, 0, time));
    count
      ..song = song
      ..plays += 1
      ..last = time;
    if (_songs.length > _maxSongs) _prune();
  }

  void addListened(int sec) => seconds += sec;

  /// Buang lagu yang paling jarang & paling lama tidak diputar.
  void _prune() {
    final sorted = _songs.entries.toList()
      ..sort((a, b) {
        final byPlays = b.value.plays.compareTo(a.value.plays);
        return byPlays != 0 ? byPlays : b.value.last.compareTo(a.value.last);
      });
    for (final e in sorted.skip(_keepSongs)) {
      _songs.remove(e.key);
    }
  }

  /// Dipakai sekali saat fitur ini pertama kali ada: hitung dari log putar.
  static Map<int, YearStats> fromLog(List<PlayEvent> log, Map<String, Song> songs) {
    final years = <int, YearStats>{};
    for (var i = 0; i < log.length; i++) {
      final song = songs[log[i].key];
      if (song == null) continue;
      final stats = years.putIfAbsent(log[i].time.year, () => YearStats(log[i].time.year));
      stats.addPlay(song, log[i].time);
      if (i + 1 < log.length) {
        stats.addListened(ListeningStats.listenedSec(log[i], log[i + 1].time));
      }
    }
    return years;
  }

  Recap recap({DateTime? now}) {
    now ??= DateTime.now();
    final artists = <String, int>{};
    for (final c in _songs.values) {
      if (c.song.artist == 'Unknown') continue;
      artists[c.song.artist] = (artists[c.song.artist] ?? 0) + c.plays;
    }
    final topSongs = _songs.values.toList()..sort((a, b) => b.plays.compareTo(a.plays));
    final topArtists = artists.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final peak = _indexOfMax(hours);
    final (persona, emoji) = ListeningStats.personaFor(peak);
    final end = DateTime(year, 12, 31);
    return Recap(
      period: 'Tahun $year',
      from: DateTime(year),
      to: now.year == year ? now : end,
      totalMinutes: (seconds / 60).round(),
      totalPlays: plays,
      uniqueSongs: _songs.length,
      topSongs: topSongs.take(5).map((c) => RankedSong(c.song, c.plays)).toList(),
      topArtists: topArtists.take(3).map((e) => RankedArtist(e.key, e.value)).toList(),
      peakHour: peak,
      persona: persona,
      personaEmoji: emoji,
      busiestMonth: _indexOfMax(months) + 1,
    );
  }

  static int _indexOfMax(List<int> values) {
    var best = 0;
    for (var i = 1; i < values.length; i++) {
      if (values[i] > values[best]) best = i;
    }
    return best;
  }

  Map<String, dynamic> toJson() => {
        'plays': plays,
        'seconds': seconds,
        'hours': hours,
        'months': months,
        'songs': [
          for (final c in _songs.values)
            {'s': c.song.toJson(), 'n': c.plays, 't': c.last.millisecondsSinceEpoch ~/ 1000},
        ],
      };

  factory YearStats.fromJson(int year, Map<String, dynamic> j) {
    final stats = YearStats(year)
      ..plays = (j['plays'] as num?)?.toInt() ?? 0
      ..seconds = (j['seconds'] as num?)?.toInt() ?? 0;
    void fill(List<int> target, dynamic source) {
      if (source is! List) return;
      for (var i = 0; i < target.length && i < source.length; i++) {
        target[i] = (source[i] as num).toInt();
      }
    }

    fill(stats.hours, j['hours']);
    fill(stats.months, j['months']);
    for (final raw in j['songs'] as List? ?? const []) {
      final m = raw as Map;
      final song = Song.fromJson(Map<String, dynamic>.from(m['s'] as Map));
      stats._songs[song.key] = _SongCount(song, (m['n'] as num).toInt(),
          DateTime.fromMillisecondsSinceEpoch(((m['t'] as num?)?.toInt() ?? 0) * 1000));
    }
    return stats;
  }

  static Map<String, dynamic> encodeAll(Map<int, YearStats> years) =>
      {for (final e in years.entries) '${e.key}': e.value.toJson()};

  static Map<int, YearStats> decodeAll(Map<String, dynamic> json) => {
        for (final e in json.entries)
          if (int.tryParse(e.key) case final year?)
            year: YearStats.fromJson(year, Map<String, dynamic>.from(e.value as Map)),
      };
}
