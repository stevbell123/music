import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/song.dart';
import 'youtube_source.dart';

/// Satu rilisan (album/single atau lagu) dari artis yang diikuti.
class Release {
  final String artist;

  /// [Album] atau [Song].
  final Object item;

  /// Kapan aplikasi pertama kali melihat rilisan ini sebagai rilisan baru.
  /// Null untuk rilisan yang sudah ada saat artis mulai diikuti.
  final DateTime? foundAt;
  const Release(this.artist, this.item, {this.foundAt});

  String get url => switch (item) {
        Album a => a.url,
        Song s => 'song:${s.key}',
        _ => '',
      };
  String get title => switch (item) {
        Album a => a.title,
        Song s => s.title,
        _ => '',
      };
  String? get artUrl => switch (item) {
        Album a => a.artUrl,
        Song s => s.artUrl,
        _ => null,
      };

  bool isNew(DateTime now) =>
      foundAt != null && now.difference(foundAt!) < FollowedArtists.newFor;

  static Map<String, dynamic> encodeItem(Object item) => switch (item) {
        Album a => {
            'kind': 'album',
            'title': a.title,
            'artist': a.artist,
            'url': a.url,
            if (a.artUrl != null) 'art': a.artUrl,
          },
        Song s => {'kind': 'song', ...s.toJson()},
        _ => const {},
      };

  static Object? decodeItem(Map<String, dynamic> j) => switch (j['kind']) {
        'album' when j['url'] is String => Album(
            title: j['title'] as String? ?? 'Tanpa judul',
            artist: j['artist'] as String? ?? 'Unknown',
            url: j['url'] as String,
            artUrl: j['art'] as String?,
          ),
        'song' => Song.fromJson(j),
        _ => null,
      };
}

class FollowedArtist {
  FollowedArtist({
    required this.name,
    this.url,
    this.artUrl,
    Set<String>? seen,
    List<Release>? latest,
    this.checkedAt,
  })  : seen = seen ?? {},
        latest = latest ?? [];

  final String name;
  String? url;
  String? artUrl;

  /// Semua link rilisan yang pernah terlihat (untuk mengenali yang baru).
  final Set<String> seen;

  /// Rilisan terbaru, terbaru dulu.
  List<Release> latest;
  DateTime? checkedAt;

  Map<String, dynamic> toJson() => {
        'name': name,
        if (url != null) 'url': url,
        if (artUrl != null) 'art': artUrl,
        'seen': seen.toList(),
        'latest': [
          for (final r in latest)
            {
              'item': Release.encodeItem(r.item),
              if (r.foundAt != null) 'found': r.foundAt!.millisecondsSinceEpoch,
            }
        ],
        if (checkedAt != null) 'checked': checkedAt!.millisecondsSinceEpoch,
      };

  factory FollowedArtist.fromJson(Map<String, dynamic> j) {
    final latest = <Release>[];
    for (final raw in j['latest'] as List? ?? const []) {
      final m = Map<String, dynamic>.from(raw as Map);
      final item = Release.decodeItem(Map<String, dynamic>.from(m['item'] as Map? ?? const {}));
      if (item == null) continue;
      final found = (m['found'] as num?)?.toInt();
      latest.add(Release(j['name'] as String, item,
          foundAt: found == null ? null : DateTime.fromMillisecondsSinceEpoch(found)));
    }
    final checked = (j['checked'] as num?)?.toInt();
    return FollowedArtist(
      name: j['name'] as String,
      url: j['url'] as String?,
      artUrl: j['art'] as String?,
      seen: {...(j['seen'] as List? ?? const []).cast<String>()},
      latest: latest,
      checkedAt: checked == null ? null : DateTime.fromMillisecondsSinceEpoch(checked),
    );
  }
}

/// Artis yang diikuti. Rilisan baru dicek saat aplikasi dibuka, paling
/// sering tiap [checkEvery], tanpa layanan latar belakang.
class FollowedArtists extends ChangeNotifier {
  FollowedArtists(this._source);

  final YoutubeSource _source;
  static const _key = 'followed_artists_v1';
  static const checkEvery = Duration(hours: 12);

  /// Berapa lama rilisan diberi tanda "Baru".
  static const newFor = Duration(days: 14);

  List<FollowedArtist> _artists = [];
  bool _checking = false;

  List<FollowedArtist> get artists => List.unmodifiable(_artists);
  bool get checking => _checking;

  FollowedArtist? _find(String name) {
    final lower = name.trim().toLowerCase();
    return _artists.where((a) => a.name.toLowerCase() == lower).firstOrNull;
  }

  bool isFollowing(String name) => _find(name) != null;

  Future<void> load() async {
    final raw = (await SharedPreferences.getInstance()).getString(_key);
    if (raw == null) return;
    try {
      _artists = (jsonDecode(raw) as List)
          .map((e) => FollowedArtist.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      notifyListeners();
    } catch (_) {
      // Data rusak: mulai dari kosong.
    }
  }

  Future<void> _save() async => (await SharedPreferences.getInstance())
      .setString(_key, jsonEncode(_artists.map((a) => a.toJson()).toList()));

  Future<void> follow(String name, {String? url, String? artUrl}) async {
    if (isFollowing(name)) return;
    final artist = FollowedArtist(name: name.trim(), url: url, artUrl: artUrl);
    _artists.insert(0, artist);
    notifyListeners();
    await _save();
    // Rilisan yang sudah ada bukan "baru"; cukup dicatat.
    unawaited(_check(artist, markNew: false).then((_) => _save()));
  }

  Future<void> unfollow(String name) async {
    final artist = _find(name);
    if (artist == null) return;
    _artists.remove(artist);
    notifyListeners();
    await _save();
  }

  /// Untuk cadangan & pemulihan (nama dan link saja).
  List<Map<String, dynamic>> exportList() => [
        for (final a in _artists)
          {'name': a.name, if (a.url != null) 'url': a.url, if (a.artUrl != null) 'art': a.artUrl}
      ];

  Future<void> importList(List<Map<String, dynamic>> items) async {
    var added = false;
    for (final m in items) {
      final name = m['name'];
      if (name is! String || name.trim().isEmpty || isFollowing(name)) continue;
      _artists.add(FollowedArtist(
          name: name.trim(), url: m['url'] as String?, artUrl: m['art'] as String?));
      added = true;
    }
    if (!added) return;
    notifyListeners();
    await _save();
    unawaited(refresh(force: true));
  }

  /// Cek rilisan baru untuk artis yang lama tidak dicek.
  Future<void> refresh({bool force = false}) async {
    if (_checking || _artists.isEmpty) return;
    final now = DateTime.now();
    final due = _artists
        .where((a) =>
            force || a.checkedAt == null || now.difference(a.checkedAt!) >= checkEvery)
        .toList();
    if (due.isEmpty) return;
    _checking = true;
    notifyListeners();
    try {
      // Dua sekaligus supaya cepat tapi tidak membebani jaringan. Tanda
      // "baru" hanya kalau daftar rilisan artis itu pernah dilihat; kalau
      // cek pertama gagal/kosong, rilisan lama tidak ikut dianggap baru.
      for (var i = 0; i < due.length; i += 2) {
        await Future.wait(due.skip(i).take(2).map((a) => _check(a, markNew: a.seen.isNotEmpty)));
      }
      await _save();
    } finally {
      _checking = false;
      notifyListeners();
    }
  }

  Future<void> _check(FollowedArtist artist, {required bool markNew}) async {
    try {
      final (url, items) = await _source
          .releases(artist.name, channelUrl: artist.url)
          .timeout(const Duration(seconds: 40));
      if (url != null) artist.url = url;
      final now = DateTime.now();
      final previous = {for (final r in artist.latest) r.url: r};
      artist.latest = [
        for (final item in items.take(8))
          () {
            final release = Release(artist.name, item);
            final old = previous[release.url];
            if (old != null) return Release(artist.name, item, foundAt: old.foundAt);
            final fresh = markNew && !artist.seen.contains(release.url);
            return Release(artist.name, item, foundAt: fresh ? now : null);
          }(),
      ];
      artist.seen.addAll(items.map((i) => Release(artist.name, i).url));
      artist.checkedAt = now;
      notifyListeners();
    } catch (_) {
      // Dicoba lagi saat aplikasi dibuka berikutnya.
    }
  }

  /// Untuk Beranda: rilisan baru dulu, lalu rilisan terbaru tiap artis.
  List<Release> feed({DateTime? now, int limit = 12}) {
    now ??= DateTime.now();
    final fresh = <Release>[
      for (final a in _artists)
        for (final r in a.latest)
          if (r.isNew(now)) r
    ]..sort((a, b) => b.foundAt!.compareTo(a.foundAt!));
    final shown = {for (final r in fresh) r.url};
    final rest = <Release>[
      for (final a in _artists)
        if (a.latest.isNotEmpty && !shown.contains(a.latest.first.url)) a.latest.first
    ];
    return [...fresh, ...rest].take(limit).toList();
  }

  int newCount({DateTime? now}) {
    now ??= DateTime.now();
    return _artists.fold(0, (n, a) => n + a.latest.where((r) => r.isNew(now!)).length);
  }
}
