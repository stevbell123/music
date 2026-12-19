import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import '../player/player_controller.dart';

/// Jendela versi PC: judul ikut lagu, ikon tray (menutup jendela = tetap
/// jalan di tray), dan jendela mini yang selalu di atas.
///
/// Semua ini hanya pelengkap: kalau tray gagal dibuat, tombol tutup kembali
/// benar-benar menutup aplikasi supaya jendela tidak "hilang".
class DesktopWindow with WindowListener, TrayListener {
  DesktopWindow._();
  static final DesktopWindow instance = DesktopWindow._();

  static const normalMinSize = Size(380, 560);
  static const miniSize = Size(400, 104);
  static const _closeToTrayKey = 'pc_close_to_tray_v1';

  /// True saat jendela mini tampil (MaterialApp menggantinya di builder).
  final ValueNotifier<bool> mini = ValueNotifier(false);

  /// Setelan: tombol tutup = sembunyikan ke tray.
  final ValueNotifier<bool> closeToTray = ValueNotifier(true);

  /// Pesan singkat untuk ditampilkan MainShell (misalnya hasil seret file).
  final StreamController<String> messages = StreamController.broadcast();

  static const _native = MethodChannel('archivemusic/desktop');

  PlayerController? _c;
  bool _trayReady = false;
  bool _busy = false;
  String? _title;
  Rect? _normalBounds;
  bool _wasMaximized = false;

  bool get trayReady => _trayReady;

  Future<void> init(PlayerController c) async {
    _c = c;
    await windowManager.ensureInitialized();
    windowManager.addListener(this);
    await windowManager.setMinimumSize(normalMinSize);
    await windowManager.setPreventClose(true);
    closeToTray.value =
        (await SharedPreferences.getInstance()).getBool(_closeToTrayKey) ?? true;
    c.addListener(_onPlayer);
    _onPlayer();
    _native.setMethodCallHandler(_onNative);
    try {
      trayManager.addListener(this);
      await trayManager.setIcon('assets/tray.ico');
      _trayReady = true;
      await trayManager.setToolTip(_tooltip());
    } catch (e) {
      debugPrint('Tray gagal: $e');
    }
  }

  Future<void> setCloseToTray(bool value) async {
    closeToTray.value = value;
    await (await SharedPreferences.getInstance()).setBool(_closeToTrayKey, value);
  }

  /// Dari runner Windows (windows/runner/flutter_window.cpp).
  Future<void> _onNative(MethodCall call) async {
    if (call.method != 'drop') return;
    final paths = (call.arguments as List).cast<String>();
    final c = _c;
    if (c == null) return;
    try {
      final count = await c.playFiles(paths);
      messages.add(count == 0
          ? 'Tidak ada file lagu di sini (mp3, m4a, flac, wav, ogg, opus)'
          : 'Memutar $count lagu dari PC');
    } catch (e) {
      messages.add('$e');
    }
  }

  // ---- Judul jendela & tooltip tray ikut lagu ----

  static String titleFor(String? title, String? artist) =>
      title == null ? 'ArchiveMusic' : '$title – $artist';

  void _onPlayer() {
    final s = _c?.currentSong;
    final title = titleFor(s?.title, s?.artist);
    if (title == _title) return;
    _title = title;
    unawaited(windowManager.setTitle(title).catchError((_) {}));
    if (_trayReady) {
      unawaited(trayManager.setToolTip(_tooltip()).catchError((_) {}));
    }
  }

  /// Tooltip tray Windows maksimal 127 karakter.
  String _tooltip() {
    final t = _title ?? 'ArchiveMusic';
    final text = t == 'ArchiveMusic' ? t : '$t\nArchiveMusic';
    return text.length <= 127 ? text : '${text.substring(0, 124)}...';
  }

  // ---- Tutup, tampilkan, keluar ----

  @override
  void onWindowClose() {
    if (closeToTray.value && _trayReady) {
      unawaited(windowManager.hide());
    } else {
      unawaited(quit());
    }
  }

  Future<void> show() async {
    if (await windowManager.isMinimized()) await windowManager.restore();
    await windowManager.show();
    await windowManager.focus();
  }

  /// Benar-benar keluar. Mesin Java ikut berhenti karena pipanya tertutup.
  Future<void> quit() async {
    if (_trayReady) {
      try {
        await trayManager.destroy();
      } catch (_) {}
    }
    await windowManager.setPreventClose(false);
    await windowManager.destroy();
  }

  // ---- Tray ----

  @override
  void onTrayIconMouseDown() => unawaited(show());

  @override
  void onTrayIconRightMouseDown() => unawaited(_popUpMenu());

  Future<void> _popUpMenu() async {
    final c = _c;
    final song = c?.currentSong;
    final playing = c != null && (c.player.playing || c.isLoading);
    String clip(String s) => s.length <= 48 ? s : '${s.substring(0, 45)}...';
    await trayManager.setContextMenu(Menu(items: [
      if (song != null) ...[
        MenuItem(label: clip('${song.title} – ${song.artist}'), disabled: true),
        MenuItem.separator(),
        MenuItem(key: 'toggle', label: playing ? 'Jeda' : 'Putar'),
        MenuItem(key: 'next', label: 'Lagu berikutnya'),
        MenuItem(key: 'previous', label: 'Lagu sebelumnya'),
        MenuItem.separator(),
      ],
      MenuItem(key: 'show', label: 'Buka ArchiveMusic'),
      MenuItem(
          key: 'mini',
          label: mini.value ? 'Kembali ke jendela biasa' : 'Jendela mini'),
      MenuItem.separator(),
      MenuItem(key: 'quit', label: 'Keluar'),
    ]));
    await trayManager.popUpContextMenu();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    final c = _c;
    Future<void> run() async {
      switch (menuItem.key) {
        case 'toggle':
          await c?.togglePlay();
        case 'next':
          await c?.skipNext();
        case 'previous':
          await c?.skipPrevious();
        case 'show':
          await show();
        case 'mini':
          await setMini(!mini.value);
          await show();
        case 'quit':
          await quit();
      }
    }

    unawaited(run().catchError((Object e) => debugPrint('Tray: $e')));
  }

  // ---- Jendela mini ----

  /// Jendela kecil tanpa bingkai yang selalu di atas jendela lain.
  /// Ukuran & posisi jendela biasa dikembalikan saat keluar.
  Future<void> setMini(bool on) async {
    if (_busy || on == mini.value) return;
    _busy = true;
    try {
      if (on) {
        _wasMaximized = await windowManager.isMaximized();
        if (_wasMaximized) await windowManager.unmaximize();
        _normalBounds = await windowManager.getBounds();
        mini.value = true;
        await windowManager.setTitleBarStyle(TitleBarStyle.hidden,
            windowButtonVisibility: false);
        await windowManager.setMinimumSize(miniSize);
        await windowManager.setSize(miniSize);
        await windowManager.setResizable(false);
        await windowManager.setAlwaysOnTop(true);
      } else {
        await windowManager.setAlwaysOnTop(false);
        await windowManager.setResizable(true);
        await windowManager.setTitleBarStyle(TitleBarStyle.normal);
        await windowManager.setMinimumSize(normalMinSize);
        final bounds = _normalBounds;
        if (bounds != null) await windowManager.setBounds(bounds);
        if (_wasMaximized) await windowManager.maximize();
        mini.value = false;
      }
    } catch (e) {
      debugPrint('Jendela mini: $e');
    } finally {
      _busy = false;
    }
  }
}
