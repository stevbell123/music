import '../models/song.dart';

final _videoTag = RegExp(
    r'\s*[\(\[][^\)\]]*\b(official|lyrics?|lirik|audio|video|mv|m/v|hd|hq|4k|visuali[sz]er|remaster(ed)?)\b[^\)\]]*[\)\]]',
    caseSensitive: false);
final _channelSuffix = RegExp(r'\s*(official|vevo|\btv\b|channel)\s*$', caseSensitive: false);

/// Rapikan lagu yang datanya berasal dari video YouTube biasa:
/// "TULUS - Monokrom (Official Music Video)" oleh "Tulus" menjadi
/// "Monokrom" oleh "Tulus".
Song tidyVideoSong(Song song) {
  var title = song.title.replaceAll(_videoTag, '').trim();
  var artist = song.artist;
  while (_channelSuffix.hasMatch(artist)) {
    final shorter = artist.replaceFirst(_channelSuffix, '').trim();
    if (shorter.isEmpty) break;
    artist = shorter;
  }
  final dash = title.indexOf(' - ');
  if (dash > 0 && dash + 3 < title.length) {
    final fromTitle = title.substring(0, dash).trim();
    // "TULUS" di judul, "Tulus" di channel: pakai satu ejaan saja supaya
    // tidak dihitung sebagai dua artis.
    if (fromTitle.toLowerCase() != artist.toLowerCase()) artist = fromTitle;
    title = title.substring(dash + 3).trim();
  }
  if (title.isEmpty) title = song.title;
  return Song(
    videoId: song.videoId,
    title: title,
    artist: artist,
    artUrl: song.artUrl,
    durationSec: song.durationSec,
  );
}

/// Judul yang disederhanakan untuk mengenali lagu sama versi lain
/// (live, remix, lirik, akustik): huruf kecil, tanpa kurung & tanda baca.
String titleKey(String title) {
  final plain = title
      .toLowerCase()
      .replaceAll(RegExp(r'[\(\[].*?[\)\]]'), '')
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
      .trim();
  return plain.isEmpty ? title.toLowerCase().trim() : plain;
}

/// Pilih lagu radio: buang yang baru saja ada di antrean (termasuk versi
/// lain dari judul yang sama), yang terlalu pendek, dan kompilasi panjang.
List<Song> pickRadioSongs(List<Song> candidates, Iterable<Song> recent, {int limit = 20}) {
  final ids = recent.map((s) => s.key).toSet();
  final titles = recent.map((s) => titleKey(s.title)).toSet();
  final picked = <Song>[];
  for (final song in candidates) {
    final duration = song.durationSec ?? 0;
    if (duration > 0 && (duration < 60 || duration > 600)) continue;
    if (!ids.add(song.key) || !titles.add(titleKey(song.title))) continue;
    picked.add(song);
    if (picked.length == limit) break;
  }
  return picked;
}
