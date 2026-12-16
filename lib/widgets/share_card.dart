import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';

import '../core/theme/app_theme.dart';

/// Ubah widget di dalam RepaintBoundary ber-[key] menjadi PNG lalu bagikan.
Future<void> shareAsImage(BuildContext context, GlobalKey key,
    {required String fileName, required String text}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 3);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (bytes == null) return;
    await Share.shareXFiles(
      [XFile.fromData(bytes.buffer.asUint8List(), mimeType: 'image/png', name: fileName)],
      text: text,
    );
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Gagal membagikan: $e')));
  }
}

/// Logo + nama ArchiveMusic untuk kartu yang dibagikan.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key});

  @override
  Widget build(BuildContext context) => const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.graphic_eq_rounded, color: archiveAccentColor, size: 22),
          SizedBox(width: 6),
          Text.rich(TextSpan(children: [
            TextSpan(
                text: 'Archive',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            TextSpan(
                text: 'Music',
                style: TextStyle(color: archiveAccentColor, fontWeight: FontWeight.w300)),
          ])),
        ],
      );
}
