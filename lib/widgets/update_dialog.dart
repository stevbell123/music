import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/theme/app_theme.dart';
import '../services/update_service.dart';
import '../services/youtube_source.dart';

Future<void> showUpdateDialog(BuildContext context, UpdateInfo update) {
  return showDialog(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: const Color(0xFF282828),
      title: Text('Update tersedia (${update.version})',
          style: const TextStyle(color: Colors.white)),
      content: SingleChildScrollView(
        child: Text(
          [
            update.notes.isEmpty ? 'Versi baru ArchiveMusic sudah tersedia.' : update.notes,
            // Versi PC belum bisa memasang sendiri.
            if (YoutubeSource.isWindows)
              'Cara pasang: tutup ArchiveMusic, ekstrak file .zip, lalu timpa folder lama.',
          ].join('\n\n'),
          style: const TextStyle(color: Colors.white70),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Nanti', style: TextStyle(color: Colors.white70)),
        ),
        TextButton(
          onPressed: () {
            Navigator.pop(dialogContext);
            launchUrl(Uri.parse(update.downloadUrl),
                mode: LaunchMode.externalApplication);
          },
          child: Text(YoutubeSource.isWindows ? 'Download untuk PC' : 'Download APK',
              style: TextStyle(color: context.accent)),
        ),
      ],
    ),
  );
}
