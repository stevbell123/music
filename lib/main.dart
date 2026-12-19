import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';

import 'core/theme/app_theme.dart';
import 'player/audio_handler.dart';
import 'player/player_controller.dart';
import 'screens/splash_screen.dart';
import 'services/library_storage.dart';
import 'services/metadata_service.dart';
import 'services/desktop_keys.dart';
import 'services/youtube_source.dart';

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
  } else {
    await _initAudioService(controller);
  }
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
        home: home,
      ),
      child: AppBootstrap(controller: controller),
    );
  }
}
