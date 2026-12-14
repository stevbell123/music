import 'package:flutter/material.dart';
import 'package:just_audio_background/just_audio_background.dart';

import 'core/theme/app_theme.dart';
import 'player/player_controller.dart';
import 'screens/main_shell.dart';
import 'services/library_storage.dart';
import 'services/metadata_service.dart';
import 'services/music_api.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await JustAudioBackground.init(
    androidNotificationChannelId: 'com.archivemusic.channel.audio',
    androidNotificationChannelName: 'ArchiveMusic Playback',
    androidNotificationOngoing: true,
  );

  final api = MusicApi();
  final controller = PlayerController(
    api: api,
    metadata: MetadataService(api),
    storage: LibraryStorage(),
  );
  await controller.init();

  runApp(ArchiveMusicApp(controller: controller));
}

class ArchiveMusicApp extends StatelessWidget {
  final PlayerController controller;
  const ArchiveMusicApp({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ArchiveMusic',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      home: MainShell(controller: controller),
    );
  }
}
