import 'dart:math';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:palette_generator/palette_generator.dart';

import '../core/theme/app_theme.dart';
import '../models/song.dart';
import '../services/library_storage.dart';
import '../services/metadata_service.dart';
import '../services/music_api.dart';

/// Satu sumber kebenaran untuk pemutar dan koleksi favorit.
/// Semua layar mendengarkan class ini, jadi tampilannya selalu ikut
/// berubah saat lagu ganti atau favorit berubah.
class PlayerController extends ChangeNotifier {
  PlayerController({
    required MusicApi api,
    required MetadataService metadata,
    required LibraryStorage storage,
  })  : _api = api,
        _metadata = metadata,
        _storage = storage;

  final MusicApi _api;
  final MetadataService _metadata;
  final LibraryStorage _storage;

  final AudioPlayer player = AudioPlayer();
  final ConcatenatingAudioSource _queue =
      ConcatenatingAudioSource(children: []);
  final Random _random = Random();

  Song? _currentSong;
  Color _dominantColor = archiveAccentColor;
  bool _isLoading = false;
  List<Song> _favorites = [];
  bool _disposed = false;

  Song? get currentSong => _currentSong;
  Color get dominantColor => _dominantColor;
  bool get isLoading => _isLoading;
  List<Song> get favorites => List.unmodifiable(_favorites);
  MetadataService get metadata => _metadata;

  bool get isCurrentFavorite =>
      _currentSong != null && _favorites.contains(_currentSong);

  Future<void> init() async {
    await player.setAudioSource(_queue);
    player.sequenceStateStream.listen(_onSequenceState);
    _favorites = await _storage.loadFavorites();
    _notify();
  }

  void _onSequenceState(SequenceState? state) {
    final tag = state?.currentSource?.tag;
    if (tag is! MediaItem) return;
    final song = Song(
      title: tag.title,
      artist: tag.artist ?? 'Unknown',
      query: tag.extras?['query'] as String? ?? tag.title,
      artUrl: tag.artUri?.toString(),
    );
    if (song.key == _currentSong?.key && song.artUrl == _currentSong?.artUrl) {
      return;
    }
    _currentSong = song;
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

  /// Cari lagu di server lalu putar. Melempar [MusicApiException] kalau gagal.
  Future<void> playQuery(String query) async {
    query = query.trim();
    if (query.isEmpty || _isLoading) return;
    _isLoading = true;
    _notify();
    try {
      final result = await _api.searchAndPlay(query);
      final art = await _metadata.albumArt(result.title, result.artist);
      final source = AudioSource.uri(
        Uri.parse(result.streamUrl),
        headers: result.headers,
        tag: MediaItem(
          id: result.streamUrl,
          album: 'ArchiveMusic',
          title: result.title,
          artist: result.artist,
          artUri: Uri.parse(art),
          extras: {'query': query},
        ),
      );
      await _queue.add(source);
      await player.seek(Duration.zero, index: _queue.length - 1);
      player.play();
    } finally {
      _isLoading = false;
      _notify();
    }
  }

  Future<void> playSong(Song song) => playQuery(song.query);

  /// Putar satu lagu acak dari daftar.
  Future<void> playRandom(List<Song> songs) async {
    if (songs.isEmpty) return;
    await playSong(songs[_random.nextInt(songs.length)]);
  }

  Future<void> toggleShuffle() async {
    final enable = !player.shuffleModeEnabled;
    if (enable) await player.shuffle();
    await player.setShuffleModeEnabled(enable);
  }

  Future<void> toggleRepeatOne() => player
      .setLoopMode(player.loopMode == LoopMode.one ? LoopMode.off : LoopMode.one);

  Future<void> toggleCurrentFavorite() async {
    final song = _currentSong;
    if (song == null) return;
    if (_favorites.contains(song)) {
      _favorites.remove(song);
    } else {
      _favorites.insert(0, song);
    }
    _notify();
    await _storage.saveFavorites(_favorites);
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
