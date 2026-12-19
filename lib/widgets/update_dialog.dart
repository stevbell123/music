import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/theme/app_theme.dart';
import '../services/desktop_updater.dart';
import '../services/desktop_window.dart';
import '../services/update_service.dart';
import '../services/youtube_source.dart';

Future<void> showUpdateDialog(BuildContext context, UpdateInfo update) async {
  // PC: pasang sendiri kalau folder aplikasi bisa ditulis.
  final updater = YoutubeSource.isWindows ? DesktopUpdater() : null;
  final selfUpdate = updater != null && await updater.canSelfUpdate();
  if (!context.mounted) return;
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
            if (selfUpdate)
              'ArchiveMusic akan mengunduh update, menutup sebentar, lalu terbuka lagi. '
                  'Data kamu tidak hilang.'
            else if (YoutubeSource.isWindows)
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
            if (selfUpdate) {
              _installOnPc(context, update, updater);
            } else {
              launchUrl(Uri.parse(update.downloadUrl),
                  mode: LaunchMode.externalApplication);
            }
          },
          child: Text(
              selfUpdate
                  ? 'Update sekarang'
                  : YoutubeSource.isWindows
                      ? 'Download untuk PC'
                      : 'Download APK',
              style: TextStyle(color: context.accent)),
        ),
      ],
    ),
  );
}

/// Unduh dengan progres, lalu serahkan ke skrip pemasang dan keluar.
Future<void> _installOnPc(
    BuildContext context, UpdateInfo update, DesktopUpdater updater) {
  final progress = ValueNotifier<double?>(null);
  final status = ValueNotifier<String>('Mengunduh update...');
  final error = ValueNotifier<String?>(null);
  var started = false;

  Future<void> run() async {
    error.value = null;
    status.value = 'Mengunduh update...';
    try {
      await updater.download(update, onProgress: (v) => progress.value = v);
      status.value = 'Memasang... ArchiveMusic akan terbuka lagi.';
      progress.value = null;
      await updater.launchInstaller(appPid: pid);
      await Future<void>.delayed(const Duration(milliseconds: 600));
      try {
        await DesktopWindow.instance.quit();
      } catch (_) {
        exit(0);
      }
    } catch (e) {
      error.value = '$e';
    }
  }

  return showDialog(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      final nav = Navigator.of(dialogContext);
      // Builder bisa dipanggil ulang (tema berganti); unduh cukup sekali.
      if (!started) {
        started = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => run());
      }
      return AlertDialog(
        backgroundColor: const Color(0xFF282828),
        title: Text('Update ${update.version}', style: const TextStyle(color: Colors.white)),
        content: ValueListenableBuilder<String?>(
          valueListenable: error,
          builder: (context, err, _) => err != null
              ? Text('Update gagal: $err', style: const TextStyle(color: Colors.redAccent))
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ValueListenableBuilder<String>(
                      valueListenable: status,
                      builder: (context, s, _) =>
                          Text(s, style: const TextStyle(color: Colors.white70)),
                    ),
                    const SizedBox(height: 16),
                    ValueListenableBuilder<double?>(
                      valueListenable: progress,
                      builder: (context, v, _) => Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          LinearProgressIndicator(
                            value: v,
                            color: context.accent,
                            backgroundColor: Colors.white12,
                          ),
                          if (v != null) ...[
                            const SizedBox(height: 6),
                            Text('${(v * 100).round()}%',
                                style: const TextStyle(color: Colors.white54, fontSize: 12)),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
        ),
        actions: [
          ValueListenableBuilder<String?>(
            valueListenable: error,
            builder: (context, err, _) => err == null
                ? const SizedBox.shrink()
                : Row(mainAxisSize: MainAxisSize.min, children: [
                    TextButton(
                      onPressed: () => nav.pop(),
                      child: const Text('Tutup', style: TextStyle(color: Colors.white70)),
                    ),
                    TextButton(
                      onPressed: run,
                      child: Text('Coba lagi', style: TextStyle(color: context.accent)),
                    ),
                  ]),
          ),
        ],
      );
    },
  );
}
