/// Satu lagu yang disimpan di koleksi (favorit, playlist).
///
/// URL stream sengaja tidak disimpan karena link dari server
/// kedaluwarsa. Saat diputar, lagu dicari ulang lewat [query].
class Song {
  final String title;
  final String artist;
  final String? artUrl;

  /// Kata kunci untuk mencari ulang lagu ini di server.
  final String query;

  const Song({
    required this.title,
    required this.artist,
    required this.query,
    this.artUrl,
  });

  /// Kunci unik untuk membandingkan lagu (judul + artis).
  String get key => '${title.toLowerCase()}|${artist.toLowerCase()}';

  Map<String, dynamic> toJson() => {
        'title': title,
        'artist': artist,
        'query': query,
        if (artUrl != null) 'artUrl': artUrl,
      };

  factory Song.fromJson(Map<String, dynamic> json) => Song(
        title: json['title'] as String? ?? 'Tanpa judul',
        artist: json['artist'] as String? ?? 'Unknown',
        query: json['query'] as String? ?? json['title'] as String? ?? '',
        artUrl: json['artUrl'] as String?,
      );

  /// Untuk data lama yang hanya menyimpan judul sebagai string.
  factory Song.fromLegacyTitle(String title) =>
      Song(title: title, artist: 'Unknown', query: title);

  @override
  bool operator ==(Object other) => other is Song && other.key == key;

  @override
  int get hashCode => key.hashCode;
}
