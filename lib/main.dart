import 'package:flutter/material.dart';
import 'package:just_audio_background/just_audio_background.dart';

import 'core/theme/app_theme.dart';
import 'player/player_controller.dart';
import 'screens/splash_screen.dart';
import 'services/library_storage.dart';
import 'services/metadata_service.dart';
import 'services/youtube_source.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await JustAudioBackground.init(
    androidNotificationChannelId: 'com.archivemusic.channel.audio',
    androidNotificationChannelName: 'ArchiveMusic Playback',
    // Tetap foreground di sela lagu. Kalau dilepas, Android 12+ melarang
    // memulainya lagi saat layar mati dan musik bisa berhenti sendiri.
    androidStopForegroundOnPause: false,
  );

  final controller = PlayerController(
    source: YoutubeSource(),
    metadata: MetadataService(),
    storage: LibraryStorage(),
  );
  // controller.init() dijalankan di AppBootstrap sambil intro tampil.
  runApp(ArchiveMusicApp(controller: controller));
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
