import '../models/play_entry.dart';
import '../models/song.dart';
import 'listening_stats.dart';

/// Playlist yang disusun aplikasi dari riwayat putar. Semua dihitung di HP.
class AutoPlaylist {
  /// time, new, top, rediscover. Dipakai layar untuk memilih ikon & warna.
  final String id;
  final String title;
  final String subtitle;
  final List<Song> songs;
  const AutoPlaylist(this.id, this.title, this.subtitle, this.songs);
}

class AutoPlaylists {
  AutoPlaylists({required this.history, required this.log, DateTime? now})
      : now = now ?? DateTime.now();

  final List<PlayEntry> history;
  final List<PlayEvent> log;
  final DateTime now;

  /// Jumlah lagu minimal supaya playlist ditampilkan.
  static const minSongs = 4;

  List<AutoPlaylist> build() => [
        timeOfDay(),
        newFinds(),
        mostPlayed(),
        rediscover(),
      ].whereType<AutoPlaylist>().toList();

  Map<String, Song> get _songs => {for (final e in history) e.song.key: e.song};

  AutoPlaylist? _make(String id, String title, String subtitle, Iterable<Song> songs) {
    final list = songs.toList();
    return list.length < minSongs ? null : AutoPlaylist(id, title, subtitle, list);
  }

  /// Rentang jam (mulai, akhir) dan judul untuk bagian hari sekarang.
  static (int, int, String, String) slotFor(int hour) {
    if (hour >= 5 && hour < 11) return (5, 11, 'Lagu pagimu', 'Yang biasa kamu putar pagi hari');
    if (hour >= 11 && hour < 15) return (11, 15, 'Teman siangmu', 'Yang biasa kamu putar siang hari');
    if (hour >= 15 && hour < 18) return (15, 18, 'Lagu soremu', 'Yang biasa kamu putar sore hari');
    if (hour >= 18) return (18, 24, 'Lagu malammu', 'Yang biasa kamu putar malam hari');
    return (0, 5, 'Teman begadang', 'Yang biasa kamu putar lewat tengah malam');
  }

  /// Lagu yang paling sering diputar di jam yang sama dengan sekarang.
  AutoPlaylist? timeOfDay() {
    final (from, to, title, subtitle) = slotFor(now.hour);
    final counts = <String, int>{};
    for (final e in log) {
      if (e.time.hour >= from && e.time.hour < to) counts[e.key] = (counts[e.key] ?? 0) + 1;
    }
    final songs = _songs;
    final ranked = counts.entries.where((e) => songs.containsKey(e.key)).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return _make('time', title, subtitle, ranked.take(30).map((e) => songs[e.key]!));
  }

  /// Lagu yang pertama kali kamu putar dalam 14 hari terakhir.
  AutoPlaylist? newFinds() {
    final since = now.subtract(const Duration(days: 14));
    final first = <String, DateTime>{};
    final plays = <String, int>{};
    for (final e in log) {
      final known = first[e.key];
      if (known == null || e.time.isBefore(known)) first[e.key] = e.time;
      plays[e.key] = (plays[e.key] ?? 0) + 1;
    }
    final fresh = history.where((entry) {
      final key = entry.song.key;
      final at = first[key];
      // Riwayat menghitung lebih banyak dari log: sudah diputar sebelum
      // log tercatat, jadi bukan lagu baru.
      return at != null && at.isAfter(since) && entry.count <= (plays[key] ?? 0);
    }).toList()
      ..sort((a, b) => first[b.song.key]!.compareTo(first[a.song.key]!));
    return _make('new', 'Baru ditemukan', 'Lagu yang baru kamu kenal 2 minggu ini',
        fresh.take(30).map((e) => e.song));
  }

  /// 50 lagu yang paling sering diputar (minimal 2 kali).
  AutoPlaylist? mostPlayed() {
    final top = history.where((e) => e.count >= 2).toList()
      ..sort((a, b) => b.count.compareTo(a.count));
    return _make('top', 'Paling sering', 'Lagu yang paling sering kamu putar',
        top.take(50).map((e) => e.song));
  }

  /// Lagu yang dulu sering diputar tapi sudah sebulan tidak didengar.
  AutoPlaylist? rediscover() {
    final before = now.subtract(const Duration(days: 30));
    final old = history.where((e) => e.count >= 3 && e.lastPlayed.isBefore(before)).toList()
      ..sort((a, b) => b.count.compareTo(a.count));
    return _make('rediscover', 'Lama tak diputar', 'Dulu sering kamu dengar, ingat lagi?',
        old.take(30).map((e) => e.song));
  }
}

/// Pilih lagu untuk Unduh pintar: favorit dulu (terbaru disukai), lalu lagu
/// yang paling sering diputar, sampai perkiraan ukurannya mencapai [limitBytes].
List<Song> pickSmartDownloads({
  required List<Song> favorites,
  required List<Song> top,
  required int limitBytes,
  required int Function(Song song) sizeOf,
  Set<String> skip = const {},
}) {
  final picked = <Song>[];
  final seen = <String>{};
  var total = 0;
  for (final song in [...favorites, ...top]) {
    if (skip.contains(song.key) || !seen.add(song.key)) continue;
    final size = sizeOf(song);
    if (total + size > limitBytes) continue;
    total += size;
    picked.add(song);
  }
  return picked;
}

/// Perkiraan ukuran file lagu: ±132 kbps (kualitas Tinggi via Wi-Fi).
int estimateSongBytes(Song song, {int kbps = 132}) =>
    (song.durationSec ?? 240) * kbps * 1000 ~/ 8;
