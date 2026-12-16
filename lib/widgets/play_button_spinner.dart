import 'package:flutter/material.dart';

/// Pengganti tombol putar/jeda selama lagu sedang disiapkan.
class PlayButtonSpinner extends StatelessWidget {
  final double size;
  final Color color;
  const PlayButtonSpinner({super.key, required this.size, required this.color});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: Padding(
          padding: EdgeInsets.all(size * 0.28),
          child: CircularProgressIndicator(strokeWidth: 2.5, color: color),
        ),
      );
}
