import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

/// Sleep timer dengan fade out: volume turun pelan-pelan di
/// [fadeDuration] terakhir, lalu musik dijeda dan volume dikembalikan.
class SleepTimer extends ChangeNotifier {
  /// [baseVolume]: volume normal lagu sekarang (bisa berbeda per lagu kalau
  /// volume diratakan). Fade out dihitung dari angka ini.
  SleepTimer(this._player, {double Function()? baseVolume})
      : _baseVolume = baseVolume ?? (() => 1.0);

  final AudioPlayer _player;
  final double Function() _baseVolume;
  static const fadeDuration = Duration(seconds: 30);

  Timer? _ticker;
  DateTime? _endsAt;
  bool _endOfTrack = false;

  bool get isActive => _ticker != null;
  bool get isEndOfTrack => _endOfTrack;

  /// Sedang mengecilkan volume (jangan diubah dari luar).
  bool get isFading {
    final r = remaining;
    return r != null && r < fadeDuration;
  }

  /// Sisa waktu (null kalau mati).
  Duration? get remaining {
    if (!isActive) return null;
    if (_endOfTrack) {
      final d = _player.duration;
      if (d == null) return null;
      final r = d - _player.position;
      return r.isNegative ? Duration.zero : r;
    }
    final r = _endsAt!.difference(DateTime.now());
    return r.isNegative ? Duration.zero : r;
  }

  void start(Duration duration) {
    _begin();
    _endOfTrack = false;
    _endsAt = DateTime.now().add(duration);
    notifyListeners();
  }

  /// Berhenti di akhir lagu yang sedang diputar.
  void startEndOfTrack() {
    _begin();
    _endOfTrack = true;
    _endsAt = null;
    notifyListeners();
  }

  void cancel() {
    _ticker?.cancel();
    _ticker = null;
    _endsAt = null;
    _endOfTrack = false;
    _player.setVolume(_baseVolume());
    notifyListeners();
  }

  /// Dipanggil pemutar sebelum pindah lagu otomatis: true = jangan lanjut.
  bool shouldStopBeforeNext() {
    if (isActive && _endOfTrack) {
      _finish();
      return true;
    }
    return false;
  }

  void _begin() {
    _ticker?.cancel();
    _player.setVolume(_baseVolume());
    _ticker = Timer.periodic(const Duration(milliseconds: 500), (_) => _tick());
  }

  void _tick() {
    final r = remaining;
    if (r == null) return;
    if (r <= const Duration(milliseconds: 600)) {
      _finish();
      return;
    }
    if (r < fadeDuration) {
      final factor = r.inMilliseconds / fadeDuration.inMilliseconds;
      _player.setVolume(_baseVolume() * factor);
    }
    notifyListeners();
  }

  void _finish() {
    _ticker?.cancel();
    _ticker = null;
    _endsAt = null;
    _endOfTrack = false;
    _player.pause().then((_) => _player.setVolume(_baseVolume()));
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }
}
