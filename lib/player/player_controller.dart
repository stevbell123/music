import 'dart:math';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:palette_generator/palette_generator.dart';

import '../core/theme/app_theme.dart';
import '../models/play_entry.dart';
import '../models/song.dart';
import '../services/library_storage.dart';
import '../services/metadata_service.dart';
import '../services/recommendation_service.dart';
import '../services/youtube_source.dart';

/// Satu sumber kebenaran untuk pemutar, favorit, dan pengaturan kualitas.
/// Semua layar mendengarkan class ini, jadi tampilannya selalu ikut
/// berubah saat lagu ganti atau favorit berubah.
class PlayerController extends ChangeNotifier {
  PlayerController({
    required YoutubeSource source,
    required MetadataService metadata,
    required LibraryStorage storage,
  })  : _source = source,
        _metadata = metadata,
        _storage = storage,
        _reco = RecommendationService(source, storage);

  final YoutubeSource _source;
  final MetadataService _metadata;
  final LibraryStorage _storage;
  final RecommendationService _reco;

  final AudioPlayer player = AudioPlayer();
  final ConcatenatingAudioSource _queue =
      ConcatenatingAudioSource(children: []);
  final Random _random = Random();

  Song? _currentSong;
  String? _currentStreamInfo;
  Color _dominantColor = archiveAccentColor;
  String? _loadingKey;
  List<Song> _favorites = [];
  AudioQuality _quality = AudioQuality.auto;
  bool _disposed = false;

  /// Riwayat putar, diurutkan dari yang terakhir diputar.
  List<PlayEntry> _history = [];
  List<Song> _recommendations = [];
  bool _recoLoading = false;
  bool _recoLoaded = false;

  Song? get currentSong => _currentSong;

  /// Contoh: "opus · 132 kbps". Null kalau belum diketahui.
  String? get currentStreamInfo => _currentStreamInfo;
  Color get dominantColor => _dominantColor;
  bool get isLoading => _loadingKey != null;
  bool isLoadingSong(Song song) => _loadingKey == song.key;
  List<Song> get favorites => List.unmodifiable(_favorites);
  AudioQuality get quality => _quality;
  MetadataService get metadata => _metadata;
  YoutubeSource get source => _source;

  LibraryStorage get storage => _storage;

  /// Lagu yang baru diputar (unik, terbaru dulu).
  List<Song> recentSongs({int limit = 6}) =>
      _history.take(limit).map((e) => e.song).toList();

  /// Lagu yang paling sering diputar (minimal 2x).
  List<Song> topSongs({int limit = 10}) {
    final list = _history.where((e) => e.count >= 2).toList()
      ..sort((a, b) => b.count.compareTo(a.count));
    return list.take(limit).map((e) => e.song).toList();
  }

  List<String> get topArtists => RecommendationService.topArtists(_history);
  List<Song> get recommendations => List.unmodifiable(_recommendations);
  bool get recoLoading => _recoLoading;
  bool get hasHistory => _history.isNotEmpty;

  bool get isCurrentFavorite =>
      _currentSong != null && _favorites.contains(_currentSong);
  bool isFavorite(Song song) => _favorites.contains(song);

  Future<void> init() async {
    await player.setAudioSource(_queue);
    player.sequenceStateStream.listen(_onSequenceState);
    _favorites = await _storage.loadFavorites();
    _quality = await _storage.loadQuality();
    _history = await _storage.loadHistory();
    _notify();
  }

  /// Muat rekomendasi (dari cache harian kalau ada).
  Future<void> loadRecommendations({bool force = false}) async {
    if (_recoLoading || (_recoLoaded && !force)) return;
    _recoLoading = true;
    _notify();
    try {
      _recommendations = await _reco.recommend(_history, forceRefresh: force);
      _recoLoaded = true;
    } catch (_) {
      // Biarkan daftar lama; layar menampilkan status kosong.
    } finally {
      _recoLoading = false;
      _notify();
    }
  }

  Future<void> clearHistory() async {
    _history = [];
    _recommendations = [];
    _recoLoaded = false;
    _notify();
    await _storage.saveHistory(_history);
    await _storage.saveRecoCache({});
    loadRecommendations();
  }

  Future<void> _recordPlay(Song song) async {
    final index = _history.indexWhere((e) => e.song == song);
    final entry = index == -1
        ? PlayEntry(song: song, count: 1, lastPlayed: DateTime.now())
        : _history[index].played(song);
    if (index != -1) _history.removeAt(index);
    _history.insert(0, entry);
    _notify();
    await _storage.saveHistory(_history);
  }

  void _onSequenceState(SequenceState? state) {
    final tag = state?.currentSource?.tag;
    if (tag is! MediaItem) return;
    final extras = tag.extras ?? const {};
    final song = Song(
      videoId: extras['videoId'] as String?,
      title: tag.title,
      artist: tag.artist ?? 'Unknown',
      artUrl: tag.artUri?.toString(),
      durationSec: tag.duration?.inSeconds,
    );
    if (song.key == _currentSong?.key) return;
    _currentSong = song;
    _currentStreamInfo = extras['streamInfo'] as String?;
    _notify();
    if (song.artUrl != null) _updatePalette(song);
  }

  Future<void> _updatePalette(Song song) async {
    Color color = archiveAccentColor;
    try {
      final palette =
          await PaletteGenerator.fromImageProvider(NetworkImage(song.artUrl!));
      color = palette.dominantColor?.color ?? archiveAccentColor;
    } catch (_) {}
    // Abaikan hasil kalau lagunya sudah ganti selama proses.
    if (_currentSong?.key != song.key) return;
    _dominantColor = color;
    _notify();
  }

  Future<List<Song>> search(String query) => _source.search(query.trim());

  /// Putar lagu. Melempar [SourceException] kalau gagal.
  Future<void> playSong(Song song) async {
    if (isLoading) return;
    _loadingKey = song.key;
    _notify();
    try {
      var target = song;
      // Favorit lama belum punya videoId: cari dulu.
      if (target.videoId == null) {
        final results = await _source.search(target.query);
        if (results.isEmpty) {
          throw SourceException('Lagu "${song.title}" tidak ditemukan');
        }
        target = results.first;
      }

      final stream = await _source.resolve(target, await effectiveQuality());
      final resolved = stream.song;
      final info = stream.bitrateKbps > 0
          ? '${stream.format} · ${stream.bitrateKbps} kbps'
          : stream.format;

      final source = AudioSource.uri(
        Uri.parse(stream.url),
        headers: stream.headers.isEmpty ? null : stream.headers,
        tag: MediaItem(
          id: resolved.videoId!,
          album: 'ArchiveMusic',
          title: resolved.title,
          artist: resolved.artist,
          artUri: resolved.artUrl == null ? null : Uri.parse(resolved.artUrl!),
          duration: resolved.durationSec == null
              ? null
              : Duration(seconds: resolved.durationSec!),
          extras: {'videoId': resolved.videoId, 'streamInfo': info},
        ),
      );
      await _queue.add(source);
      await player.seek(Duration.zero, index: _queue.length - 1);
      player.play();
      await _recordPlay(resolved);

      // Lengkapi data favorit lama dengan videoId & cover.
      final favIndex = _favorites.indexOf(song);
      if (favIndex != -1 && song.videoId == null) {
        _favorites[favIndex] = resolved;
        await _storage.saveFavorites(_favorites);
      }
    } finally {
      _loadingKey = null;
      _notify();
    }
  }

  /// Cari lalu putar hasil teratas (dipakai di Beranda).
  Future<void> playQuery(String query) async {
    final results = await _source.search(query);
    if (results.isEmpty) throw SourceException('"$query" tidak ditemukan');
    await playSong(results.first);
  }

  /// Putar satu lagu acak dari daftar.
  Future<void> playRandom(List<Song> songs) async {
    if (songs.isEmpty) return;
    await playSong(songs[_random.nextInt(songs.length)]);
  }

  /// Kualitas yang benar-benar dipakai sekarang (mode Otomatis dicek
  /// ke jaringan: Wi-Fi = Tinggi, data seluler = Seimbang).
  Future<AudioQuality> effectiveQuality() async {
    if (_quality != AudioQuality.auto) return _quality;
    return await _source.isMetered() ? AudioQuality.balanced : AudioQuality.high;
  }

  Future<void> setQuality(AudioQuality quality) async {
    _quality = quality;
    _notify();
    await _storage.saveQuality(quality);
  }

  Future<void> toggleShuffle() async {
    final enable = !player.shuffleModeEnabled;
    if (enable) await player.shuffle();
    await player.setShuffleModeEnabled(enable);
  }

  Future<void> toggleRepeatOne() => player
      .setLoopMode(player.loopMode == LoopMode.one ? LoopMode.off : LoopMode.one);

  Future<void> toggleFavorite(Song song) async {
    if (_favorites.contains(song)) {
      _favorites.remove(song);
    } else {
      _favorites.insert(0, song);
    }
    _notify();
    await _storage.saveFavorites(_favorites);
  }

  Future<void> toggleCurrentFavorite() async {
    final song = _currentSong;
    if (song != null) await toggleFavorite(song);
  }

  Future<void> removeFavorite(Song song) async {
    _favorites.remove(song);
    _notify();
    await _storage.saveFavorites(_favorites);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    player.dispose();
    super.dispose();
  }
}
