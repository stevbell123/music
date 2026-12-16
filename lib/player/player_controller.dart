import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:palette_generator/palette_generator.dart';

import '../core/theme/app_theme.dart';
import '../models/equalizer_settings.dart';
import '../models/play_entry.dart';
import '../models/song.dart';
import '../services/backup.dart';
import '../services/json_file.dart';
import '../services/library_storage.dart';
import '../services/listening_stats.dart';
import '../services/metadata_service.dart';
import '../services/mood.dart';
import '../services/offline_store.dart';
import '../services/recommendation_service.dart';
import '../services/song_text.dart';
import '../services/year_stats.dart';
import '../services/youtube_source.dart';
import '../widgets/cover_image.dart';
import 'cache_writer.dart';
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
    offline = OfflineStore(source, qualityFor: effectiveQuality, locate: _locate);
  }

  final YoutubeSource _source;
  final MetadataService _metadata;
  final LibraryStorage _storage;
  final RecommendationService _reco;

  final AudioPlayer player = AudioPlayer();
  late final SleepTimer sleepTimer;

  /// Unduhan & cache. Punya listener sendiri supaya progres unduh tidak
  /// menggambar ulang seluruh aplikasi.
  late final OfflineStore offline;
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

  /// Nomor konteks: berubah kalau pengguna memutar daftar lain.
  int _contextId = 0;

  /// Radio: antrean diisi lagu mirip kalau hampir habis.
  bool _radio = true;
  final Set<String> _radioKeys = {};
  Future<void>? _radioRequest;
  int _radioRequestContext = 0;

  /// Menyimpan lagu yang sedang diputar ke cache.
  CacheWriter? _cacheWriter;

  EqualizerSettings _equalizer = const EqualizerSettings();

  /// Antrean & posisi terakhir, supaya bisa dilanjutkan saat dibuka lagi.
  JsonFile? _sessionFile;
  Duration _resumeAt = Duration.zero;
  AppLifecycleListener? _lifecycle;
  Object? _widgetState;

  Map<int, YearStats> _years = {};
  JsonFile? _yearsFile;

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
  bool get canSkipNext => upNext.isNotEmpty || _radio;

  bool get radioEnabled => _radio;
  bool get radioLoading => _radioRequest != null;

  /// True kalau lagu di antrean berasal dari radio.
  bool isFromRadio(Song song) => _radioKeys.contains(song.key);

  EqualizerSettings get equalizer => _equalizer;

  /// Lagu dari sesi sebelumnya yang belum dimuat, atau pemutar sedang mati.
  bool get _needsLoad => player.processingState == ProcessingState.idle;

  /// Posisi & durasi untuk ditampilkan, termasuk saat lagu belum dimuat.
  Duration get shownPosition =>
      isLoading ? _resumeAt : (_needsLoad ? _resumeAt : player.position);
  Duration get shownDuration {
    final known = Duration(seconds: _currentSong?.durationSec ?? 0);
    return isLoading || _needsLoad ? known : player.duration ?? known;
  }

  /// Bisa digeser hanya kalau lagunya sudah dimuat.
  bool get canSeek => !isLoading && !_needsLoad;

  Uri? artUriFor(Song song) {
    final url = song.artUrl;
    if (url == null) return null;
    final file = OfflineStore.artFiles[url];
    return file == null ? Uri.parse(url) : Uri.file(file);
  }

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

  /// Rekap tahunan, terbaru dulu.
  List<Recap> get yearRecaps => (_years.values.where((y) => y.plays > 0).toList()
        ..sort((a, b) => b.year.compareTo(a.year)))
      .map((y) => y.recap())
      .toList();

  // ------------------------------------------------------------------ init

  Future<void> init() async {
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
    _radio = await _storage.loadRadio();
    _equalizer = await _storage.loadEqualizer();
    player.androidAudioSessionIdStream.listen((_) {
      if (_equalizer.enabled) _applyEqualizer();
    });
    player.playingStream.listen((playing) {
      _syncWidget();
      if (!playing) _saveSession();
    });
    _source.onControl(_onWidgetCommand);

    final dirs = await _source.dirs();
    if (dirs != null) {
      try {
        await offline.init(dirs);
      } catch (_) {
        // Tanpa penyimpanan offline, streaming tetap jalan.
      }
      await _loadYears(JsonFile('${dirs.files}/tahunan.json'));
      await _restoreSession(JsonFile('${dirs.noBackup}/sesi.json'));
      _lifecycle = AppLifecycleListener(onPause: _saveSession);
    }
    _notify();
  }

  Future<void> _loadYears(JsonFile file) async {
    _yearsFile = file;
    final data = await file.read();
    try {
      if (data != null) {
        _years = YearStats.decodeAll(data);
        return;
      }
    } catch (_) {
      // File rusak: hitung ulang dari log.
    }
    _years = YearStats.fromLog(_playLog, {for (final e in _history) e.song.key: e.song});
  }

  // --------------------------------------------- lanjutkan sesi terakhir

  Future<void> _restoreSession(JsonFile file) async {
    final data = await file.read();
    _sessionFile = file;
    // Pengguna mungkin sudah keburu memutar lagu.
    if (data == null || _currentSong != null || isLoading) return;
    try {
      final songs = (data['songs'] as List)
          .map((e) => Song.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      final index = (data['index'] as num).toInt();
      final song = songs[index];
      _context = songs;
      _contextIndex = index;
      _radioKeys.addAll((data['radio'] as List? ?? const []).cast<String>());
      _resumeAt = Duration(seconds: (data['position'] as num?)?.toInt() ?? 0);
      _showSong(song, null);
    } catch (_) {
      // Data sesi rusak: mulai dari kosong.
    }
  }

  void _saveSession() {
    final song = _currentSong;
    if (song == null || _contextIndex < 0 || _contextIndex >= _context.length) return;
    // Cukup beberapa lagu sebelum dan puluhan lagu sesudahnya.
    final start = max(0, _contextIndex - 10);
    final songs = _context.sublist(start, min(_context.length, _contextIndex + 50));
    _sessionFile?.write({
      'songs': songs.map((s) => s.toJson()).toList(),
      'index': _contextIndex - start,
      'position': shownPosition.inSeconds,
      'radio': songs.map((s) => s.key).where(_radioKeys.contains).toList(),
    });
  }

  // ---------------------------------------------------- widget & equalizer

  void _onWidgetCommand(String command) {
    Future<void> run() => switch (command) {
          'toggle' => togglePlay(),
          'next' => skipNext(),
          'previous' => skipPrevious(),
          _ => Future.value(),
        };
    if (command == 'refreshWidget') {
      _widgetState = null;
      _syncWidget();
    }
    run().catchError((_) {});
  }

  void _syncWidget() {
    final song = _currentSong;
    final playing = player.playing || isLoading;
    final state = (song?.key, playing);
    if (state == _widgetState) return;
    _widgetState = state;
    _source.updateWidget(song,
        playing: playing, art: song == null ? null : artUriFor(song)?.toString());
  }

  Future<bool> _applyEqualizer() => _source.applyEqualizer(
        session: player.androidAudioSessionId,
        enabled: _equalizer.enabled,
        gains: _equalizer.gains.map((db) => (db * 100).round()).toList(),
        bass: (_equalizer.bass * 1000).round(),
      );

  /// False kalau HP tidak mendukung equalizer.
  Future<bool> setEqualizer(EqualizerSettings settings) async {
    _equalizer = settings;
    _notify();
    await _storage.saveEqualizer(settings);
    return _applyEqualizer();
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
    _years = {};
    _recommendations = [];
    _recoLoaded = false;
    _notify();
    await _yearsFile?.write({});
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
    final now = DateTime.now();
    if (_playLog.isNotEmpty) {
      // Lama dengar lagu sebelumnya baru diketahui sekarang.
      final last = _playLog.last;
      _years[last.time.year]?.addListened(ListeningStats.listenedSec(last, now));
    }
    _years.putIfAbsent(now.year, () => YearStats(now.year)).addPlay(song, now);
    _playLog.add(PlayEvent(song.key, now, song.durationSec ?? 0));
    _notify();
    _yearsFile?.write(YearStats.encodeAll(_years));
    await _storage.saveHistory(_history);
    await _storage.savePlayLog(_playLog.map((e) => e.toJson()).toList());
  }

  // --------------------------------------------------------------- pemutar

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
          ResizeImage(coverProvider(song.artUrl!), width: 120));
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

  /// Lagu selesai: lanjut ke antrean (atau radio), kecuali sleep timer
  /// minta berhenti.
  Future<void> _onCompleted() async {
    if (sleepTimer.shouldStopBeforeNext()) return;
    final token = _loadToken;
    if (upNext.isEmpty) {
      await _extendRadio();
      if (token != _loadToken) return;
    }
    if (upNext.isEmpty) return _rewind();
    await _autoPlayFrom(_contextIndex + 1);
  }

  /// Antrean habis: kembali ke awal lagu dengan tombol "putar".
  Future<void> _rewind() async {
    await player.pause();
    await player.seek(Duration.zero);
  }

  /// Auto-lanjut yang tidak berhenti di satu lagu bermasalah: lagu yang
  /// gagal dilewati, dan kalau internet mati dicari yang ada di HP.
  Future<void> _autoPlayFrom(int index) async {
    final id = _contextId;
    for (var attempt = 0; attempt < 3 && index < _context.length; attempt++) {
      try {
        return await _playContextAt(index);
      } catch (_) {
        if (id != _contextId) return;
        final saved =
            _context.indexWhere((s) => offline.entryFor(s) != null, index + 1);
        index = saved == -1 ? index + 1 : saved;
      }
    }
    await player.pause();
  }

  // ----------------------------------------------------------------- radio

  Future<void> setRadio(bool enabled) async {
    _radio = enabled;
    if (!enabled && _contextIndex >= 0) {
      _context = [
        ..._context.take(_contextIndex + 1),
        ...upNext.where((s) => !isFromRadio(s)),
      ];
    }
    _notify();
    await _storage.saveRadio(enabled);
    if (enabled && _currentSong != null) _fillQueue();
  }

  /// Tambah lagu mirip kalau antrean hampir habis.
  Future<void> _extendRadio() {
    if (!_radio || upNext.length > 1 || _context.isEmpty) return Future.value();
    final running = _radioRequest;
    if (running != null && _radioRequestContext == _contextId) return running;
    late final Future<void> request;
    request = _loadRadio().whenComplete(() {
      if (_radioRequest == request) _radioRequest = null;
      _notify();
    });
    _radioRequest = request;
    _radioRequestContext = _contextId;
    _notify();
    return request;
  }

  Future<void> _loadRadio() async {
    final id = _contextId;
    final seed = _context.last.videoId ?? _currentSong?.videoId;
    if (seed == null) return;
    try {
      final songs = await _source.mix(seed).timeout(_resolveTimeout);
      if (id != _contextId) return;
      final recent = [..._context.reversed.take(60), ...recentSongs(limit: 10)];
      final picked = pickRadioSongs(songs, recent);
      _radioKeys.addAll(picked.map((s) => s.key));
      _context = [..._context, ...picked];
    } catch (_) {
      // Radio hanya pelengkap; dicoba lagi di lagu berikutnya.
    }
  }

  /// Siapkan lagu-lagu berikutnya di latar belakang.
  Future<void> _fillQueue() async {
    await _extendRadio();
    await _prefetchNext();
  }

  Future<List<Song>> search(String query) => _source.search(query.trim());

  /// Putar satu lagu saja (mis. dari hasil pencarian). Antrean konteks
  /// diganti dengan lagu ini. Melempar [SourceException] kalau gagal.
  Future<void> playSong(Song song) async {
    _newContext([song]);
    _contextIndex = 0;
    await _load(song);
  }

  void _newContext(List<Song> songs) {
    _contextId++;
    _radioKeys.clear();
    _context = songs;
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
    _newContext(list);
    await _playContextAt(startIndex);
  }

  Future<void> _playContextAt(int index) async {
    if (index < 0 || index >= _context.length) return;
    _contextIndex = index;
    _notify();
    await _load(_context[index]);
  }

  /// Lompat ke lagu ke-[offset] di daftar "Berikutnya".
  Future<void> playFromQueue(int offset) => _playContextAt(_contextIndex + 1 + offset);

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
    if (upNext.isEmpty) {
      final token = _loadToken;
      await _extendRadio();
      if (token != _loadToken) return;
    }
    if (upNext.isEmpty) throw const SourceException('Belum ada lagu berikutnya');
    await _playContextAt(_contextIndex + 1);
  }

  /// Putar/lanjutkan. Lagu dari sesi sebelumnya dimuat dulu.
  Future<void> resume() async {
    final song = _currentSong;
    if (song == null || isLoading) return;
    if (_needsLoad) return _load(song, startAt: _resumeAt);
    unawaited(player.play());
  }

  Future<void> pause() => player.pause();

  Future<void> togglePlay() => player.playing && !_needsLoad ? pause() : resume();

  Future<void> skipPrevious() async {
    if (_contextIndex <= 0 || (canSeek && player.position > const Duration(seconds: 3))) {
      await player.seek(Duration.zero);
    } else {
      await _playContextAt(_contextIndex - 1);
    }
  }

  /// Muat & putar lagu. Ketukan terbaru selalu menang (lagu yang masih
  /// loading dibatalkan), ada batas waktu, dan kalau stream pertama macet
  /// otomatis dicoba ulang dengan stream M4A yang paling kompatibel.
  Future<void> _load(Song song, {Duration startAt = Duration.zero}) async {
    final token = ++_loadToken;
    final previous = _currentSong;
    final previousInfo = _currentStreamInfo;
    final previousResumeAt = _resumeAt;
    _sourceReplaced = false;
    _resumeAt = startAt;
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
      // Lagu lama/impor tanpa videoId: cari dulu.
      final target =
          song.videoId == null ? await _locate(song).timeout(_resolveTimeout) : song;
      if (token != _loadToken) return;

      final played = await _start(target, token, startAt);
      if (token != _loadToken) return;
      if (played == null) {
        // Supaya tombolnya kembali ke "putar", bukan seolah sedang jalan.
        await player.pause();
        throw SourceException('"${song.title}" gagal dimuat. Coba lagi atau pilih lagu lain.');
      }
      if (startAt == Duration.zero) await _recordPlay(played);
      _saveSession();
      _fillQueue();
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
        if (!_sourceReplaced && previous != null) {
          _resumeAt = previousResumeAt;
          _showSong(previous, previousInfo);
        }
        _notify();
      }
    }
  }

  /// Sudah mulai mengganti isi pemutar untuk permintaan terakhir?
  bool _sourceReplaced = false;

  /// Mulai lagu dari file di HP atau streaming. Null kalau semua gagal.
  Future<Song?> _start(Song target, int token, Duration startAt) async {
    final quality = await effectiveQuality();
    final saved = offline.entryFor(target);
    // Cache kualitas rendah tidak dipakai kalau sekarang bisa Tinggi.
    final goodEnough = saved != null &&
        (saved.downloaded ||
            quality != AudioQuality.high ||
            saved.quality == AudioQuality.high);
    if (token != _loadToken) return null;
    if (goodEnough && await _startFile(saved, token, startAt)) return saved.song;
    if (token != _loadToken) return null;

    try {
      var stream = await _resolve(target, quality);
      if (token != _loadToken) return null;
      if (await _startStream(stream, quality, token, startAt)) return stream.song;
      if (token != _loadToken) return null;
      // Coba ulang dengan stream M4A (AAC) yang paling kompatibel.
      _prefetched.remove(target.key);
      stream = await _source
          .resolve(target, AudioQuality.compat, urgent: true)
          .timeout(_resolveTimeout);
      if (token != _loadToken) return null;
      if (await _startStream(stream, AudioQuality.compat, token, startAt)) {
        return stream.song;
      }
      return null;
    } catch (_) {
      // Tidak ada internet: kualitas rendah dari cache masih lebih baik.
      if (saved != null && !goodEnough && token == _loadToken) {
        if (await _startFile(saved, token, startAt)) return saved.song;
      }
      rethrow;
    }
  }

  Future<bool> _startFile(OfflineEntry entry, int token, Duration startAt) {
    offline.markUsed(entry);
    return _startSource(AudioSource.file(entry.path), entry.song,
        '${entry.info} · offline', token, startAt);
  }

  Future<Song> _locate(Song song) async {
    final results = await _source.search(song.query);
    if (results.isEmpty) {
      throw SourceException('Lagu "${song.title}" tidak ditemukan');
    }
    // Lengkapi data lama (favorit/playlist) dengan videoId & cover.
    await _upgradeSong(song, results.first);
    return results.first;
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

  Future<bool> _startStream(
      ResolvedStream stream, AudioQuality quality, int token, Duration startAt) {
    final resolved = stream.song;
    final writer = offline.cacheWriterFor(stream, quality, stream.info);
    final source = ChunkedAudioSource(
      Uri.parse(stream.url),
      length: stream.contentLength,
      contentType: stream.mimeType,
      headers: stream.headers,
      cache: writer,
      refresh: () async {
        final fresh = await _source.resolve(resolved, quality).timeout(_resolveTimeout);
        return fresh.contentLength == stream.contentLength ? Uri.parse(fresh.url) : null;
      },
    );
    return _startSource(source, resolved, stream.info, token, startAt, writer: writer);
  }

  /// Pasang sumber ke pemutar lalu tunggu sampai benar-benar siap.
  /// False kalau macet/ditolak dalam [_startTimeout].
  Future<bool> _startSource(
      AudioSource source, Song song, String info, int token, Duration startAt,
      {CacheWriter? writer}) async {
    _sourceReplaced = true;
    _cacheWriter?.discard();
    _cacheWriter = writer;
    try {
      // Selalu muat ulang penuh: setelah error, ExoPlayer berhenti dan hanya
      // hidup lagi lewat load (menambah antrean + seek tidak cukup).
      await player
          .setAudioSource(source, initialPosition: startAt)
          .timeout(_startTimeout);
      if (token != _loadToken) return true;
      _showSong(song, info);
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
    final position = _resumeAt = player.position;
    _prefetched.remove(song.key);
    try {
      await _load(song, startAt: position);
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
    if (offline.entryFor(next) != null) return;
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

  // -------------------------------------------------- cadangkan & pulihkan

  LibraryData get _library => LibraryData(
        favorites: _favorites,
        playlists: _playlists,
        history: _history,
        playLog: _playLog,
        years: _years,
      );

  String exportBackup() => _library.encode();

  /// Gabungkan isi file cadangan. Melempar [FormatException] kalau filenya
  /// tidak valid.
  Future<LibraryData> importBackup(String text) async {
    final backup = LibraryData.decode(text);
    final merged = _library.merge(backup);
    _favorites = merged.favorites;
    _playlists = merged.playlists;
    _history = merged.history;
    _playLog = merged.playLog;
    _years = merged.years;
    _recoLoaded = false;
    _notify();
    await _storage.saveFavorites(_favorites);
    await _storage.savePlaylists(_playlists);
    await _storage.saveHistory(_history);
    await _storage.savePlayLog(_playLog.map((e) => e.toJson()).toList());
    await _yearsFile?.write(YearStats.encodeAll(_years));
    loadRecommendations();
    return backup;
  }

  void _notify() {
    if (_disposed) return;
    notifyListeners();
    _syncWidget();
  }

  @override
  void dispose() {
    _disposed = true;
    _lifecycle?.dispose();
    _cacheWriter?.discard();
    offline.dispose();
    sleepTimer.dispose();
    player.dispose();
    super.dispose();
  }
}
