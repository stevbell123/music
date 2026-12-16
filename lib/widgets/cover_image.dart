import 'dart:io';

import 'package:flutter/material.dart';

import '../services/metadata_service.dart';
import '../services/offline_store.dart';

/// Gambar cover: dari HP kalau lagunya sudah diunduh, kalau tidak internet.
ImageProvider coverProvider(String url) {
  final path = OfflineStore.artFiles[url];
  if (path != null) return FileImage(File(path));
  return NetworkImage(url);
}

/// Gambar cover yang ringan: di-decode sesuai ukuran tampil
/// (cacheWidth), jadi hemat RAM walau daftar lagunya panjang.
class CoverImage extends StatelessWidget {
  final String? url;
  final String fallbackTitle;
  final double size;
  final double radius;

  const CoverImage({
    super.key,
    required this.url,
    required this.fallbackTitle,
    required this.size,
    this.radius = 6,
  });

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final px = (size * dpr).round().clamp(64, 720);
    final placeholder = Container(
      width: size,
      height: size,
      color: const Color(0xFF1E1E1E),
      alignment: Alignment.center,
      child: Icon(Icons.music_note_rounded,
          color: Colors.white24, size: size * 0.4),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image(
        image: ResizeImage(coverProvider(url ?? placeholderArt(fallbackTitle)), width: px),
        width: size,
        height: size,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        frameBuilder: (context, child, frame, sync) => sync
            ? child
            : AnimatedOpacity(
                opacity: frame == null ? 0 : 1,
                duration: const Duration(milliseconds: 200),
                child: child,
              ),
        loadingBuilder: (context, child, progress) =>
            progress == null ? child : placeholder,
        errorBuilder: (_, __, ___) => placeholder,
      ),
    );
  }
}
