import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';

import 'core/theme/app_theme.dart';
import 'player/audio_handler.dart';
import 'player/player_controller.dart';
import 'screens/splash_screen.dart';
import 'services/library_storage.dart';
import 'services/metadata_service.dart';
import 'services/pc_link_manager.dart';
import 'services/desktop_keys.dart';
import 'services/desktop_window.dart';
import 'services/youtube_source.dart';
import 'widgets/desktop_layout.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (YoutubeSource.isWindows) {
    // Versi PC: pemutar media_kit (libmpv). Buffer kecil supaya hemat RAM;
    // audio YouTube tetap diambil per potongan oleh ChunkedAudioSource.
    JustAudioMediaKit.title = 'ArchiveMusic';
    JustAudioMediaKit.bufferSize = 4 * 1024 * 1024;
    JustAudioMediaKit.pitch = false;
    JustAudioMediaKit.ensureInitialized(windows: true, linux: false);
  }
  final controller = PlayerController(
    source: YoutubeSource(),
    metadata: MetadataService(),
    storage: LibraryStorage(),
  );
  // HP: notifikasi, layar kunci, tombol headset. PC (audio_service_win):
  // sesi media Windows, jadi lagu tampil di panel volume, notch/dock, dan
  // tombol media keyboard ikut berfungsi.
  if (YoutubeSource.isWindows) {
    // Di PC ini hanya tampilan tambahan: gagal pun aplikasi tetap jalan.
    try {
      await _initAudioService(controller);
    } catch (e) {
      debugPrint('Sesi media Windows gagal: $e');
    }
    DesktopKeys(controller).attach();
    // Judul jendela ikut lagu, ikon tray, jendela mini.
    try {
      await DesktopWindow.instance.init(controller);
    } catch (e) {
      debugPrint('Pengatur jendela gagal: $e');
    }
  } else {
    await _initAudioService(controller);
  }
  // HP <-> PC lewat Wi-Fi (menunggu koleksi selesai dimuat).
  unawaited(PcLinkManager.instance.init(controller));
  // controller.init() dijalankan di AppBootstrap sambil intro tampil.
  runApp(ArchiveMusicApp(controller: controller));
}

Future<void> _initAudioService(PlayerController controller) async {
  await AudioService.init(
    builder: () => ArchiveAudioHandler(controller),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.archivemusic.channel.audio',
      androidNotificationChannelName: 'ArchiveMusic Playback',
      androidNotificationIcon: 'drawable/ic_logo_mono',
      // Tetap foreground di sela lagu. Kalau dilepas, Android 12+ melarang
      // memulainya lagi saat layar mati dan musik bisa berhenti sendiri.
      androidStopForegroundOnPause: false,
    ),
  );
}

class ArchiveMusicApp extends StatelessWidget {
  final PlayerController controller;
  const ArchiveMusicApp({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    // Tema ikut warna cover lagu: aksen berubah, MaterialApp menganimasikannya.
    return ValueListenableBuilder<AppColors>(
      valueListenable: controller.themeColors,
      builder: (context, colors, home) => MaterialApp(
        title: 'ArchiveMusic',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark(colors),
        builder: YoutubeSource.isWindows ? _desktopBuilder : null,
        home: home,
      ),
      child: AppBootstrap(controller: controller),
    );
  }

  /// PC: jendela ringkas (mini / lirik) menutupi aplikasi utama, yang tetap hidup di
  /// belakangnya (Offstage) supaya tab & pencarian tidak hilang.
  Widget _desktopBuilder(BuildContext context, Widget? child) {
    final app = child ?? const SizedBox.shrink();
    return ValueListenableBuilder<CompactMode?>(
      valueListenable: DesktopWindow.instance.compact,
      // Struktur tetap sama di semua mode, jadi aplikasi tidak dibangun ulang.
      builder: (context, mode, _) => Stack(fit: StackFit.expand, children: [
        Offstage(offstage: mode != null, child: app),
        if (mode == CompactMode.mini)
          Positioned.fill(child: DesktopMiniPlayer(controller: controller)),
        if (mode == CompactMode.lyrics)
          Positioned.fill(child: DesktopLyricsBar(controller: controller)),
      ]),
    );
  }
}
