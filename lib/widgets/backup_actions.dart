import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../player/player_controller.dart';

void _say(ScaffoldMessengerState messenger, String text, {bool error = false}) =>
    messenger.showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: error ? Colors.redAccent : null,
      duration: const Duration(seconds: 4),
    ));

/// Simpan koleksi ke file pilihan pengguna (mis. Google Drive / Download).
Future<void> backupLibrary(BuildContext context, PlayerController c) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final day = DateTime.now().toIso8601String().substring(0, 10);
  try {
    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Simpan cadangan',
      fileName: 'archivemusic-$day.json',
      bytes: utf8.encode(c.exportBackup()),
    );
    if (path == null) return;
    navigator.pop();
    _say(messenger, 'Cadangan tersimpan');
  } catch (e) {
    navigator.pop();
    _say(messenger, 'Gagal menyimpan cadangan: $e', error: true);
  }
}

Future<void> restoreLibrary(BuildContext context, PlayerController c) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  try {
    final result = await FilePicker.platform.pickFiles(withData: true);
    final bytes = result?.files.single.bytes;
    if (bytes == null) return;
    final backup = await c.importBackup(utf8.decode(bytes, allowMalformed: true));
    navigator.pop();
    _say(
        messenger,
        'Dipulihkan: ${backup.favorites.length} favorit, '
        '${backup.playlists.length} playlist, ${backup.history.length} riwayat');
  } on FormatException catch (e) {
    navigator.pop();
    _say(messenger, e.message, error: true);
  } catch (e) {
    navigator.pop();
    _say(messenger, 'Gagal memulihkan: $e', error: true);
  }
}
