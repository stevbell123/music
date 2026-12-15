import 'song.dart';

/// Satu baris riwayat: lagu, berapa kali diputar, dan kapan terakhir.
class PlayEntry {
  final Song song;
  final int count;
  final DateTime lastPlayed;

  const PlayEntry({
    required this.song,
    required this.count,
    required this.lastPlayed,
  });

  PlayEntry played(Song updated) => PlayEntry(
        song: updated,
        count: count + 1,
        lastPlayed: DateTime.now(),
      );

  Map<String, dynamic> toJson() => {
        'song': song.toJson(),
        'count': count,
        'last': lastPlayed.millisecondsSinceEpoch,
      };

  factory PlayEntry.fromJson(Map<String, dynamic> json) => PlayEntry(
        song: Song.fromJson(Map<String, dynamic>.from(json['song'] as Map)),
        count: (json['count'] as num?)?.toInt() ?? 1,
        lastPlayed: DateTime.fromMillisecondsSinceEpoch(
            (json['last'] as num?)?.toInt() ?? 0),
      );
}
