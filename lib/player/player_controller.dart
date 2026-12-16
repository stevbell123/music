import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:palette_generator/palette_generator.dart';

import '../core/theme/app_theme.dart';
import '../models/play_entry.dart';
import '../models/song.dart';
import '../services/library_storage.dart';
import '../services/listening_stats.dart';
import '../services/metadata_service.dart';
import '../services/mood.dart';
import '../services/recommendation_service.dart';
import '../services/youtube_source.dart';
import 'chunked_audio_source.dart';
import 'sleep_timer.dart';

/// Satu sumber kebenaran untuk pemutar, antrean, koleksi (favorit &
/// playlist), riwayat, dan pengaturan. Semua layar mendengarkan class
/// ini, jadi tampilannya selalu ikut berubah.
class PlayerController extends ChangeNotifier {
  PlayerController({
    required YoutubeSource source,
    required MetadataService metadata,
    required LibraryStorage storage,
  })  : _source = source,
        _metadata = metadata,
        _storage = storage,
        _reco = RecommendationService(source, storage) {
    sleepTimer = SleepTimer(player);
  }

  final YoutubeSource _source;
  final MetadataService _metadata;
  final LibraryStorage _storage;
  final RecommendationService _reco;

  final AudioPlayer player = AudioPlayer();
  late final SleepTimer sleepTimer;
  final Random _random = Random();

  /// Warna tema yang mengikuti cover lagu (dipakai MaterialApp & latar).
  final ValueNotifier<AppColors> themeColors = ValueNotifier(AppColors.initial);

  /// Setiap permintaan putar dapat nomor; yang terbaru yang menang.
  int _loadToken = 0;

  /// Link audio siap pakai: lagu berikutnya dan yang baru diputar.
  final Map<String, (ResolvedStream, DateTime, AudioQuality)> _prefetched = {};

  static const _resolveTimeout = Duration(seconds: 25);
  static const _startTimeout = Duration(seconds: 15);

  Song? _currentSong;
  String? _currentStreamInfo;
  Color _dominantColor = archiveAccentColor;
  String? _loadingKey;
  List<Song> _favorites = [];
  Map<String, List<Song>> _playlists = {};
  AudioQuality _quality = AudioQuality.auto;
  bool _disposed = false;

  /// Antrean "konteks" (playlist / daftar yang sedang diputar berurutan).
  List<Song> _context = [];
  int _contextIndex = -1;
  bool _shuffle = false;

  /// Riwayat putar ringkas (per lagu) dan log kejadian (per putar).
  List<PlayEntry> _history = [];
  List<PlayEvent> _playLog = [];

  List<Song> _recommendations = [];
  bool _recoLoading = false;
  bool _recoLoaded = false;

  Mood _mood = Mood.forTime(DateTime.now());
  List<Song> _moodSongs = [];
  bool _moodLoading = false;

  // ---------------------------------------------------------------- getters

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

  bool get isCurrentFavorite =>
      _currentSong != null && _favorites.contains(_currentSong);
  bool isFavorite(Song song) => _favorites.contains(song);

  List<String> get playlistNames => _playlists.keys.toList();
  List<Song> playlist(String name) => List.unmodifiable(_playlists[name] ?? const []);

  /// Lagu berikutnya di antrean konteks.
  List<Song> get upNext => _contextIndex < 0
      ? List.unmodifiable(_context)
      : List.unmodifiable(_context.sublist(min(_contextIndex + 1, _context.length)));
  bool get shuffleEnabled => _shuffle;
  bool get canSkipNext => upNext.isNotEmpty;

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

  Mood get mood => _mood;
  List<Song> get moodSongs => List.unmodifiable(_moodSongs);
  bool get moodLoading => _moodLoading;

  ListeningStats get stats => ListeningStats(
        _playLog,
        {for (final e in _history) e.song.key: e.song},
      );

  // ------------------------------------------------------------------ init

  Future<void> init() async {
    player.sequenceStateStream.listen(_onSequenceState);
    player.processingStateStream.listen((state) {
      if (state == ProcessingState.completed) _onCompleted();
    });
    // Link audio bisa kedaluwarsa/ditolak di tengah lagu: muat ulang sekali.
    player.playbackEventStream.listen((_) {}, onError: (Object e, StackTrace st) {
      _recoverFromError();
    });
    _favorites = await _storage.loadFavorites();
    _playlists = await _storage.loadPlaylists();
    _quality = await _storage.loadQuality();
    _history = await _storage.loadHistory();
    _playLog = (await _storage.loadPlayLog()).map(PlayEvent.fromJson).toList();
    _notify();
  }

  // ------------------------------------------------- rekomendasi & mood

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

  /// Lagu untuk mood sesuai jam sekarang (cache per hari per mood).
  Future<void> loadMood({bool force = false}) async {
    final mood = Mood.forTime(DateTime.now());
    if (_moodLoading) return;
    if (!force && mood.id == _mood.id && _moodSongs.isNotEmpty) return;
    _mood = mood;
    _moodLoading = true;
    _notify();
    try {
      final today = DateTime.now().toIso8601String().substring(0, 10);
      final cache = await _storage.loadMoodCache();
      final entry = cache[mood.id];
      if (!force && entry is Map && entry['day'] == today) {
        _moodSongs = (entry['songs'] as List)
            .map((e) => Song.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      } else {
        _moodSongs = (await _source.search(mood.query)).take(15).toList();
        cache[mood.id] = {
          'day': today,
          'songs': _moodSongs.map((s) => s.toJson()).toList(),
        };
        await _storage.saveMoodCache(cache);
      }
    } catch (_) {
      // Tetap tampilkan kartu mood tanpa daftar lagu.
    } finally {
      _moodLoading = false;
      _notify();
    }
  }

  Future<void> clearHistory() async {
    _history = [];
    _playLog = [];
    _recommendations = [];
    _recoLoaded = false;
    _notify();
    await _storage.saveHistory(_history);
    await _storage.savePlayLog(const []);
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
    _playLog.add(PlayEvent(song.key, DateTime.now(), song.durationSec ?? 0));
    _notify();
    await _storage.saveHistory(_history);
    await _storage.savePlayLog(_playLog.map((e) => e.toJson()).toList());
  }

  // --------------------------------------------------------------- pemutar

  void _onSequenceState(SequenceState? state) {
    final tag = state?.currentSource?.tag;
    if (tag is! MediaItem) return;
    // Abaikan kabar dari lagu lama saat lagu baru sedang disiapkan.
    if (!tag.id.endsWith('#$_loadToken')) return;
    final extras = tag.extras ?? const {};
    final song = Song(
      videoId: extras['videoId'] as String?,
      title: tag.title,
      artist: tag.artist ?? 'Unknown',
      artUrl: tag.artUri?.toString(),
      durationSec: tag.duration?.inSeconds,
    );
    _showSong(song, extras['streamInfo'] as String?);
  }

  void _showSong(Song song, String? streamInfo) {
    final changed = song.key != _currentSong?.key;
    if (!changed && streamInfo == _currentStreamInfo) return;
    _currentSong = song;
    _currentStreamInfo = streamInfo;
    _notify();
    if (changed && song.artUrl != null) _updatePalette(song);
  }

  Future<void> _updatePalette(Song song) async {
    Color dominant = archiveAccentColor;
    Color vivid = archiveAccentColor;
    try {
      // Gambar diperkecil dulu supaya hitung warnanya ringan.
      final palette = await PaletteGenerator.fromImageProvider(
          ResizeImage(NetworkImage(song.artUrl!), width: 120));
      dominant = palette.dominantColor?.color ?? archiveAccentColor;
      vivid = palette.vibrantColor?.color ??
          palette.lightVibrantColor?.color ??
          palette.dominantColor?.color ??
          archiveAccentColor;
    } catch (_) {}
    // Abaikan hasil kalau lagunya sudah ganti selama proses.
    if (_currentSong?.key != song.key) return;
    _dominantColor = dominant;
    themeColors.value = AppColors.fromCover(dominant: dominant, vivid: vivid);
    _notify();
  }

  /// Lagu selesai dan tidak ada lagu berikutnya di pemutar: lanjut ke
  /// antrean konteks (playlist), kecuali sleep timer minta berhenti.
  void _onCompleted() {
    if (sleepTimer.shouldStopBeforeNext()) return;
    if (upNext.isNotEmpty) {
      _playContextAt(_contextIndex + 1).catchError((_) {});
    }
  }

  Future<List<Song>> search(String query) => _source.search(query.trim());

  /// Putar satu lagu saja (mis. dari hasil pencarian). Antrean konteks
  /// diganti dengan lagu ini. Melempar [SourceException] kalau gagal.
  Future<void> playSong(Song song) async {
    _context = [song];
    _contextIndex = 0;
    await _load(song);
  }

  /// Putar daftar lagu berurutan (playlist, favorit, mood).
  Future<void> playList(List<Song> songs, {int start = 0, bool shuffle = false}) async {
    if (songs.isEmpty) return;
    final list = List<Song>.from(songs);
    var startIndex = start.clamp(0, list.length - 1);
    if (shuffle) {
      final first = list.removeAt(shuffle && start == 0 ? _random.nextInt(list.length) : startIndex);
      list.shuffle(_random);
      list.insert(0, first);
      startIndex = 0;
    }
    _shuffle = shuffle;
    _context = list;
    await _playContextAt(startIndex);
  }

  Future<void> _playContextAt(int index) async {
    if (index < 0 || index >= _context.length) return;
    _contextIndex = index;
    _notify();
    await _load(_context[index]);
  }

  /// Sisipkan lagu tepat setelah lagu yang sedang diputar.
  void playNext(Song song) {
    _ensureContext();
    final existing = _context.indexOf(song);
    if (existing > _contextIndex) _context.removeAt(existing);
    _context.insert(_contextIndex + 1, song);
    _notify();
  }

  /// Tambahkan ke akhir antrean.
  void addToQueue(Song song) {
    _ensureContext();
    _context.add(song);
    _notify();
  }

  void removeFromQueue(Song song) {
    final i = _context.lastIndexOf(song);
    if (i > _contextIndex) {
      _context.removeAt(i);
      _notify();
    }
  }

  void _ensureContext() {
    if (_contextIndex >= 0) return;
    _context = [if (_currentSong != null) _currentSong!];
    _contextIndex = _context.isEmpty ? -1 : 0;
  }

  Future<void> skipNext() async {
    if (upNext.isNotEmpty) await _playContextAt(_contextIndex + 1);
  }

  Future<void> skipPrevious() async {
    if (player.position > const Duration(seconds: 3) || _contextIndex <= 0) {
      await player.seek(Duration.zero);
    } else {
      await _playContextAt(_contextIndex - 1);
    }
  }

  /// Muat & putar lagu. Ketukan terbaru selalu menang (lagu yang masih
  /// loading dibatalkan), ada batas waktu, dan kalau stream pertama macet
  /// otomatis dicoba ulang dengan stream M4A yang paling kompatibel.
  Future<void> _load(Song song) async {
    final token = ++_loadToken;
    final previous = _currentSong;
    final previousInfo = _currentStreamInfo;
    var replaced = false;
    _loadingKey = song.key;
    // Tanggapi ketukan seketika: lagu lama berhenti, lagu baru tampil.
    // Saat auto-lanjut/pemulihan jangan dijeda: di latar belakang, Android
    // bisa mencabut foreground service begitu pemutar berstatus jeda.
    if (!_recovering && player.processingState != ProcessingState.completed) {
      unawaited(player.pause());
    }
    _showSong(song, null);
    _notify();
    try {
      var target = song;
      // Lagu lama/impor tanpa videoId: cari dulu.
      if (target.videoId == null) {
        final results = await _source.search(target.query).timeout(_resolveTimeout);
        if (results.isEmpty) {
          throw SourceException('Lagu "${song.title}" tidak ditemukan');
        }
        target = results.first;
      }
      if (token != _loadToken) return;

      final quality = await effectiveQuality();
      var stream = await _resolve(target, quality);
      if (token != _loadToken) return;

      replaced = true;
      var started = await _startStream(stream, quality, token);
      if (!started && token == _loadToken) {
        // Coba ulang dengan stream M4A (AAC) yang paling kompatibel.
        _prefetched.remove(target.key);
        stream = await _source
            .resolve(target, AudioQuality.compat, urgent: true)
            .timeout(_resolveTimeout);
        if (token != _loadToken) return;
        started = await _startStream(stream, AudioQuality.compat, token);
      }
      if (token != _loadToken) return;
      if (!started) {
        // Supaya tombolnya kembali ke "putar", bukan seolah sedang jalan.
        await player.pause();
        throw SourceException('"${song.title}" gagal dimuat. Coba lagi atau pilih lagu lain.');
      }

      await _recordPlay(stream.song);
      // Lengkapi data lama (favorit/playlist) dengan videoId & cover.
      if (song.videoId == null) await _upgradeSong(song, stream.song);
      _prefetchNext();
    } on SourceException {
      // Kegagalan lagu yang sudah ditinggalkan tidak perlu ditampilkan.
      if (token == _loadToken) rethrow;
    } on TimeoutException {
      if (token == _loadToken) {
        throw SourceException('Koneksi lambat, "${song.title}" belum bisa dimuat. Coba lagi.');
      }
    } finally {
      if (token == _loadToken) {
        _loadingKey = null;
        // Gagal sebelum pemutar sempat diganti: tampilkan lagu lama lagi.
        if (!replaced && previous != null) _showSong(previous, previousInfo);
        _notify();
      }
    }
  }

  Future<ResolvedStream> _resolve(Song song, AudioQuality quality) async {
    final cached = _prefetched[song.key];
    if (cached != null &&
        cached.$3 == quality &&
        DateTime.now().difference(cached.$2) < const Duration(hours: 1)) {
      return cached.$1;
    }
    final stream =
        await _source.resolve(song, quality, urgent: true).timeout(_resolveTimeout);
    _remember(song, stream, quality);
    return stream;
  }

  void _remember(Song song, ResolvedStream stream, AudioQuality quality) {
    _prefetched.remove(song.key);
    _prefetched[song.key] = (stream, DateTime.now(), quality);
    if (_prefetched.length > 20) _prefetched.remove(_prefetched.keys.first);
  }

  /// Pasang stream ke pemutar lalu tunggu sampai benar-benar siap.
  /// False kalau macet/ditolak dalam [_startTimeout].
  Future<bool> _startStream(ResolvedStream stream, AudioQuality quality, int token) async {
    final resolved = stream.song;
    final info = stream.bitrateKbps > 0
        ? '${stream.format} · ${stream.bitrateKbps} kbps'
        : stream.format;
    final source = ChunkedAudioSource(
      Uri.parse(stream.url),
      length: stream.contentLength,
      contentType: stream.mimeType,
      headers: stream.headers,
      refresh: () async {
        final fresh = await _source.resolve(resolved, quality).timeout(_resolveTimeout);
        return fresh.contentLength == stream.contentLength ? Uri.parse(fresh.url) : null;
      },
      tag: MediaItem(
        id: '${resolved.videoId}#$token',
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
    try {
      // Selalu muat ulang penuh: setelah error, ExoPlayer berhenti dan hanya
      // hidup lagi lewat load (menambah antrean + seek tidak cukup).
      await player.setAudioSource(source).timeout(_startTimeout);
      if (token != _loadToken) return true;
      unawaited(player.play());
      return true;
    } catch (_) {
      return false;
    }
  }

  bool _recovering = false;
  String? _lastRecoveredKey;
  DateTime _lastRecoveredAt = DateTime(2000);

  Future<void> _recoverFromError() async {
    final song = _contextIndex >= 0 && _contextIndex < _context.length
        ? _context[_contextIndex]
        : _currentSong;
    if (song == null || _recovering || isLoading) return;
    // Maksimal sekali per lagu per menit, supaya tidak berulang terus.
    if (_lastRecoveredKey == song.key &&
        DateTime.now().difference(_lastRecoveredAt) < const Duration(minutes: 1)) {
      return;
    }
    _lastRecoveredKey = song.key;
    _lastRecoveredAt = DateTime.now();
    _recovering = true;
    final position = player.position;
    _prefetched.remove(song.key);
    try {
      await _load(song);
      if (position > const Duration(seconds: 2)) await player.seek(position);
    } catch (_) {
      // Biarkan; pengguna bisa memilih lagu lain.
    } finally {
      _recovering = false;
    }
  }

  /// Siapkan link lagu berikutnya di latar belakang supaya pindah lagu
  /// terasa instan.
  Future<void> _prefetchNext() async {
    if (upNext.isEmpty) return;
    final next = upNext.first;
    if (next.videoId == null || _prefetched.containsKey(next.key)) return;
    try {
      final quality = await effectiveQuality();
      final stream = await _source.resolve(next, quality).timeout(_resolveTimeout);
      _remember(next, stream, quality);
    } catch (_) {}
  }

  Future<void> _upgradeSong(Song old, Song resolved) async {
    final fav = _favorites.indexOf(old);
    if (fav != -1) {
      _favorites[fav] = resolved;
      await _storage.saveFavorites(_favorites);
    }
    var changed = false;
    for (final list in _playlists.values) {
      final i = list.indexOf(old);
      if (i != -1) {
        list[i] = resolved;
        changed = true;
      }
    }
    if (changed) await _storage.savePlaylists(_playlists);
    final c = _context.indexOf(old);
    if (c != -1) _context[c] = resolved;
  }

  /// Cari lalu putar hasil teratas.
  Future<void> playQuery(String query) async {
    final results = await _source.search(query);
    if (results.isEmpty) throw SourceException('"$query" tidak ditemukan');
    await playSong(results.first);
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

  /// Acak sisa antrean (lagu yang sedang diputar tetap).
  void toggleShuffle() {
    _shuffle = !_shuffle;
    if (_shuffle && _contextIndex >= 0 && _contextIndex + 1 < _context.length) {
      final rest = _context.sublist(_contextIndex + 1)..shuffle(_random);
      _context = [..._context.sublist(0, _contextIndex + 1), ...rest];
    }
    _notify();
  }

  Future<void> toggleRepeatOne() => player
      .setLoopMode(player.loopMode == LoopMode.one ? LoopMode.off : LoopMode.one);

  // --------------------------------------------------------------- favorit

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

  // -------------------------------------------------------------- playlist

  /// Nama unik: "Nama", "Nama (2)", ...
  String uniquePlaylistName(String name) {
    name = name.trim().isEmpty ? 'Playlist baru' : name.trim();
    if (!_playlists.containsKey(name)) return name;
    var i = 2;
    while (_playlists.containsKey('$name ($i)')) {
      i++;
    }
    return '$name ($i)';
  }

  Future<String> createPlaylist(String name, {List<Song> songs = const []}) async {
    final unique = uniquePlaylistName(name);
    _playlists[unique] = List<Song>.from(songs);
    _notify();
    await _storage.savePlaylists(_playlists);
    return unique;
  }

  Future<void> deletePlaylist(String name) async {
    _playlists.remove(name);
    _notify();
    await _storage.savePlaylists(_playlists);
  }

  Future<String> renamePlaylist(String oldName, String newName) async {
    if (oldName == newName.trim() || !_playlists.containsKey(oldName)) return oldName;
    final unique = uniquePlaylistName(newName);
    _playlists = {
      for (final e in _playlists.entries)
        if (e.key == oldName) unique: e.value else e.key: e.value,
    };
    _notify();
    await _storage.savePlaylists(_playlists);
    return unique;
  }

  /// True kalau ditambahkan, false kalau sudah ada.
  Future<bool> addToPlaylist(String name, Song song) async {
    final list = _playlists.putIfAbsent(name, () => []);
    if (list.contains(song)) return false;
    list.add(song);
    _notify();
    await _storage.savePlaylists(_playlists);
    return true;
  }

  Future<void> removeFromPlaylist(String name, Song song) async {
    _playlists[name]?.remove(song);
    _notify();
    await _storage.savePlaylists(_playlists);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    sleepTimer.dispose();
    player.dispose();
    super.dispose();
  }
}
