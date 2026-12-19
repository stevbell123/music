/// Satu lagu. URL stream sengaja tidak disimpan karena link dari
/// YouTube kedaluwarsa; saat diputar, link diambil ulang dari [videoId].
class Song {
  /// ID video YouTube. Null untuk data favorit lama (sebelum versi ini),
  /// yang akan dicari ulang lewat [query] saat diputar.
  final String? videoId;
  final String title;
  final String artist;
  final String? artUrl;
  final int? durationSec;

  const Song({
    required this.title,
    required this.artist,
    this.videoId,
    this.artUrl,
    this.durationSec,
  });

  /// Lagu dari file di PC (diseret ke jendela): [videoId] = `file:<path>`.
  /// Tidak lewat YouTube, tidak masuk riwayat, dan tidak ikut sinkron.
  static const localPrefix = 'file:';
  static const localArtist = 'File lokal';

  bool get isLocal => videoId?.startsWith(localPrefix) ?? false;
  String? get localPath => isLocal ? videoId!.substring(localPrefix.length) : null;

  /// Kata kunci untuk mencari ulang lagu kalau [videoId] tidak ada.
  String get query => artist == 'Unknown' ? title : '$title $artist';

  String get key =>
      videoId ?? '${title.toLowerCase()}|${artist.toLowerCase()}';

  String get durationText {
    final d = durationSec;
    if (d == null || d <= 0) return '';
    return '${d ~/ 60}:${(d % 60).toString().padLeft(2, '0')}';
  }

  Song copyWith({String? videoId, String? artUrl, int? durationSec}) => Song(
        title: title,
        artist: artist,
        videoId: videoId ?? this.videoId,
        artUrl: artUrl ?? this.artUrl,
        durationSec: durationSec ?? this.durationSec,
      );

  Map<String, dynamic> toJson() => {
        'title': title,
        'artist': artist,
        if (videoId != null) 'videoId': videoId,
        if (artUrl != null) 'artUrl': artUrl,
        if (durationSec != null) 'durationSec': durationSec,
      };

  factory Song.fromJson(Map<String, dynamic> json) => Song(
        title: json['title'] as String? ?? 'Tanpa judul',
        artist: json['artist'] as String? ?? 'Unknown',
        videoId: json['videoId'] as String?,
        artUrl: json['artUrl'] as String?,
        durationSec: (json['durationSec'] as num?)?.toInt(),
      );

  /// Untuk data lama yang hanya menyimpan judul sebagai string.
  factory Song.fromLegacyTitle(String title) =>
      Song(title: title, artist: 'Unknown');

  @override
  bool operator ==(Object other) => other is Song && other.key == key;

  @override
  int get hashCode => key.hashCode;
}
