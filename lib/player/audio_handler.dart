import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';

import 'player_controller.dart';

/// Penghubung ke notifikasi, layar kunci, headset, dan jam tangan.
/// Tombol next/prev memakai antrean [PlayerController].
class ArchiveAudioHandler extends BaseAudioHandler with SeekHandler {
  ArchiveAudioHandler(this._c) {
    _c.addListener(_update);
    _c.player.playbackEventStream.listen((_) => _update(), onError: (_, __) {});
    _c.player.playingStream.listen((_) => _update());
  }

  static const _favoriteAction = 'favorite';

  final PlayerController _c;
  bool _stopped = true;
  Object? _lastItem;

  AudioPlayer get _player => _c.player;

  void _update() {
    final song = _c.currentSong;
    if (song == null) return;
    if (_player.playing || _c.isLoading) _stopped = false;
    // Sesi sebelumnya yang baru dipulihkan belum perlu notifikasi.
    if (_stopped) return;

    final duration = _c.isLoading || _player.duration == null
        ? (song.durationSec == null ? null : Duration(seconds: song.durationSec!))
        : _player.duration;
    final art = _c.artUriFor(song);
    final signature = (song.key, song.title, duration, art);
    if (signature != _lastItem) {
      _lastItem = signature;
      mediaItem.add(MediaItem(
        id: song.key,
        album: 'ArchiveMusic',
        title: song.title,
        artist: song.artist,
        artUri: art,
        duration: duration,
      ));
    }

    final playing = _player.playing || _c.isLoading;
    final favorite = _c.isCurrentFavorite;
    playbackState.add(PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        if (playing) MediaControl.pause else MediaControl.play,
        MediaControl.skipToNext,
        MediaControl.custom(
          androidIcon: favorite ? 'drawable/ic_heart' : 'drawable/ic_heart_outline',
          label: favorite ? 'Hapus dari Disukai' : 'Suka',
          name: _favoriteAction,
        ),
      ],
      systemActions: const {MediaAction.seek},
      androidCompactActionIndices: const [0, 1, 2],
      processingState: _processingState(),
      playing: playing,
      updatePosition: _c.isLoading ? Duration.zero : _player.position,
      bufferedPosition: _c.isLoading ? Duration.zero : _player.bufferedPosition,
      speed: _player.speed,
    ));
  }

  AudioProcessingState _processingState() {
    if (_c.isLoading) return AudioProcessingState.loading;
    return switch (_player.processingState) {
      // Idle di sini berarti error/ganti lagu, bukan berhenti. Kalau
      // dilaporkan idle, Android mematikan service dan musik ikut mati.
      ProcessingState.idle => AudioProcessingState.buffering,
      ProcessingState.loading => AudioProcessingState.loading,
      ProcessingState.buffering => AudioProcessingState.buffering,
      ProcessingState.ready => AudioProcessingState.ready,
      ProcessingState.completed => AudioProcessingState.completed,
    };
  }

  @override
  Future<void> play() => _c.resume();

  @override
  Future<void> pause() => _c.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> skipToNext() => _c.skipNext().catchError((_) {});

  @override
  Future<void> skipToPrevious() => _c.skipPrevious().catchError((_) {});

  @override
  Future<dynamic> customAction(String name, [Map<String, dynamic>? extras]) async {
    if (name == _favoriteAction) await _c.toggleCurrentFavorite();
  }

  /// Notifikasi digeser / sistem minta berhenti.
  @override
  Future<void> stop() async {
    await _c.pause();
    _stopped = true;
    _lastItem = null;
    playbackState.add(PlaybackState(processingState: AudioProcessingState.idle));
    await super.stop();
  }

  /// Aplikasi digeser dari daftar aplikasi: musik yang sedang jalan
  /// diteruskan, kalau sedang jeda notifikasinya dibersihkan.
  @override
  Future<void> onTaskRemoved() async {
    if (!_player.playing && !_c.isLoading) await stop();
  }
}
