import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../player/player_controller.dart';

/// Pintasan keyboard versi PC. Tombol media (play/next/prev di keyboard
/// atau headset) sudah diurus sesi media Windows lewat audio_service.
///
/// - Spasi: putar / jeda
/// - Ctrl + kanan / kiri: lagu berikutnya / sebelumnya
/// - Shift + kanan / kiri: maju / mundur 10 detik
///
/// Tidak aktif saat sedang mengetik (kolom pencarian, nama playlist).
class DesktopKeys {
  DesktopKeys(PlayerController c)
      : this.custom(
          togglePlay: c.togglePlay,
          next: c.skipNext,
          previous: c.skipPrevious,
          seekBy: (d) async {
            final p = c.player;
            final total = p.duration;
            var to = p.position + d;
            if (to < Duration.zero) to = Duration.zero;
            if (total != null && to > total) to = total;
            await p.seek(to);
          },
          hasSong: () => c.currentSong != null,
        );

  @visibleForTesting
  DesktopKeys.custom({
    required this.togglePlay,
    required this.next,
    required this.previous,
    required this.seekBy,
    required this.hasSong,
    bool Function()? isTyping,
  }) : isTyping = isTyping ?? _isTyping;

  final Future<void> Function() togglePlay;
  final Future<void> Function() next;
  final Future<void> Function() previous;
  final Future<void> Function(Duration) seekBy;
  final bool Function() hasSong;
  final bool Function() isTyping;

  static const seekStep = Duration(seconds: 10);

  void attach() => HardwareKeyboard.instance.addHandler(handle);

  /// True kalau tombol dipakai di sini (tidak diteruskan ke tombol lain).
  bool handle(KeyEvent e) {
    if (e is KeyUpEvent || !hasSong() || isTyping()) return false;
    final kb = HardwareKeyboard.instance;
    final key = e.logicalKey;
    final repeat = e is KeyRepeatEvent;

    Future<void>? action;
    if (key == LogicalKeyboardKey.space && !repeat && !kb.isControlPressed) {
      action = togglePlay();
    } else if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowLeft) {
      final forward = key == LogicalKeyboardKey.arrowRight;
      if (kb.isControlPressed && !repeat) {
        action = forward ? next() : previous();
      } else if (kb.isShiftPressed) {
        action = seekBy(forward ? seekStep : -seekStep);
      }
    }
    if (action == null) return false;
    unawaited(action.catchError((_) {}));
    return true;
  }

  static bool _isTyping() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    if (ctx.widget is EditableText) return true;
    return ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }
}
