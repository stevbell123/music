import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/song.dart';
import '../player/player_controller.dart';
import 'pc_link.dart';
import 'youtube_source.dart';

/// Pengatur sambungan HP <-> PC untuk kedua sisi:
/// - PC: menyalakan/mematikan server dan menyimpan kode pasangan.
/// - HP: menyimpan PC yang dipasangkan, sinkron (juga otomatis), remote.
class PcLinkManager {
  PcLinkManager._();
  static final PcLinkManager instance = PcLinkManager._();

  static const _enabledKey = 'pc_link_enabled_v1';
  static const _codeKey = 'pc_link_code_v1';
  static const autoSyncEvery = Duration(minutes: 15);

  PlayerController? _c;

  /// Pesan untuk ditampilkan MainShell (hasil pasang / sinkron).
  final StreamController<String> messages = StreamController.broadcast();

  // ---------------------------------------------------------------- PC

  PcLinkServer? _server;
  final ValueNotifier<bool> serverOn = ValueNotifier(false);
  /// Kode pasangan 8 huruf (ditampilkan di PC, ada di QR).
  final ValueNotifier<String> pairCode = ValueNotifier('');
  int get port => _server?.port ?? pcLinkDefaultPort;
  ValueListenable<String?>? get lastSync => _server?.lastSync;

  // ---------------------------------------------------------------- HP

  final _store = PcPairingStore();
  final ValueNotifier<PcPairing?> pairing = ValueNotifier(null);
  DateTime? _lastAutoSync;
  bool _syncing = false;

  Future<void> init(PlayerController c) async {
    _c = c;
    // Sinkron sebelum koleksi dimuat bisa menimpa data: tunggu dulu.
    await c.ready;
    try {
      if (YoutubeSource.isWindows) {
        final prefs = await SharedPreferences.getInstance();
        var code = prefs.getString(_codeKey) ?? '';
        if (code.length != 8) {
          code = newPairCode();
          await prefs.setString(_codeKey, code);
        }
        pairCode.value = code;
        if (prefs.getBool(_enabledKey) ?? false) await setServer(true);
      } else {
        pairing.value = await _store.load();
        unawaited(autoSync());
      }
    } catch (e) {
      debugPrint('PcLink: $e');
    }
  }

  // ---------------------------------------------------------------- PC

  /// Nyalakan server. Windows Firewall bisa bertanya sekali: izinkan untuk
  /// jaringan pribadi supaya HP bisa tersambung.
  Future<void> setServer(bool on) async {
    final c = _c;
    if (c == null) return;
    if (on && _server == null) {
      final server = PcLinkServer(
        host: _ControllerHost(c),
        code: pairCode.value,
        deviceName: Platform.localHostname,
      );
      await server.start();
      _server = server;
    } else if (!on && _server != null) {
      await _server!.stop();
      _server = null;
    }
    serverOn.value = on;
    await (await SharedPreferences.getInstance()).setBool(_enabledKey, on);
  }

  /// Kode baru: HP yang lama harus memindai ulang.
  Future<void> newCode() async {
    final code = newPairCode();
    _server?.code = code;
    pairCode.value = code;
    await (await SharedPreferences.getInstance()).setString(_codeKey, code);
  }

  // ---------------------------------------------------------------- HP

  PcLinkClient? client() {
    final p = pairing.value;
    return p == null ? null : PcLinkClient(p);
  }

  /// Pasangkan dengan PC (dari QR atau ketikan), lalu langsung sinkron.
  Future<String> pair(PcPairing p) async {
    final client = PcLinkClient(p);
    try {
      final name = await client.info();
      final saved = PcPairing(host: p.host, port: p.port, code: p.code, name: name);
      pairing.value = saved;
      await _store.save(saved);
    } finally {
      client.close();
    }
    return syncNow();
  }

  /// Dari tautan archivemusic://pair?... (pintasan "pair:<uri>").
  Future<void> pairFromLink(String link) async {
    final p = PcPairing.fromUri(Uri.parse(link));
    if (p == null) {
      messages.add('Tautan pasangan PC tidak valid. Pindai QR lagi.');
      return;
    }
    try {
      messages.add(await pair(p));
    } catch (e) {
      messages.add('$e');
    }
  }

  Future<void> unpair() async {
    pairing.value = null;
    await _store.save(null);
  }

  /// Sinkron dua arah. Hasilnya kalimat untuk ditampilkan.
  Future<String> syncNow() async {
    final c = _c;
    final client = this.client();
    if (c == null || client == null) throw PcLinkException('Belum tersambung ke PC');
    if (_syncing) return 'Sinkron sedang berjalan';
    _syncing = true;
    try {
      final before = (c.favorites.length, c.playlistNames.length);
      final merged = await client.sync(c.exportForSync());
      await c.importBackup(merged);
      _lastAutoSync = DateTime.now();
      final added = c.favorites.length - before.$1;
      final lists = c.playlistNames.length - before.$2;
      final name = pairing.value?.name ?? 'PC';
      if (added <= 0 && lists <= 0) return 'Tersinkron dengan $name';
      return 'Tersinkron dengan $name: '
          '${[if (added > 0) '$added lagu disukai baru', if (lists > 0) '$lists playlist baru'].join(', ')}';
    } finally {
      _syncing = false;
      client.close();
    }
  }

  /// Saat aplikasi dibuka/kembali: sinkron diam-diam kalau sudah lama.
  Future<void> autoSync() async {
    if (pairing.value == null || _syncing) return;
    final last = _lastAutoSync;
    if (last != null && DateTime.now().difference(last) < autoSyncEvery) return;
    _lastAutoSync = DateTime.now();
    try {
      await syncNow();
    } catch (_) {
      // PC mati atau beda jaringan: biasa saja, coba lagi nanti.
    }
  }

  /// "Putar di PC" dari menu lagu.
  Future<void> playOnPc(Song song) async {
    final client = this.client();
    if (client == null) throw PcLinkException('Belum tersambung ke PC');
    try {
      await client.playOnPc(song);
    } finally {
      client.close();
    }
  }
}

/// Server PC memakai PlayerController lewat antarmuka kecil ini.
class _ControllerHost implements LinkHost {
  _ControllerHost(this.c);
  final PlayerController c;

  @override
  String exportLibrary() => c.exportForSync();

  @override
  Future<String> mergeLibrary(String json) async {
    await c.importBackup(json);
    return c.exportForSync();
  }

  @override
  RemoteState remoteState() {
    final song = c.currentSong;
    final art = song?.artUrl;
    return RemoteState(
      title: song?.title,
      artist: song?.artist,
      artUrl: art != null && art.startsWith('http') ? art : null,
      playing: c.player.playing,
      loading: c.isLoading,
      position: c.shownPosition,
      duration: c.shownDuration,
      favorite: c.isCurrentFavorite,
      hasNext: c.canSkipNext,
    );
  }

  @override
  Future<void> remoteCommand(String command, Map<String, dynamic> args) async {
    // Ganti lagu bisa makan beberapa detik: jawab dulu, muat di belakang.
    void later(Future<void> Function() action) =>
        unawaited(action().catchError((Object e) => debugPrint('Remote: $e')));
    switch (command) {
      case 'toggle':
        await c.togglePlay();
      case 'next':
        later(c.skipNext);
      case 'previous':
        later(c.skipPrevious);
      case 'seek':
        final ms = (args['ms'] as num?)?.toInt();
        if (ms != null && c.canSeek) await c.player.seek(Duration(milliseconds: ms));
      case 'favorite':
        await c.toggleCurrentFavorite();
      case 'play':
        final json = args['song'];
        if (json is Map) {
          final song = Song.fromJson(Map<String, dynamic>.from(json));
          if (!song.isLocal) later(() => c.playSong(song));
        }
    }
  }
}
