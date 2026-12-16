import 'dart:io';

/// Menyimpan audio ke file sambil diputar. Pemutar boleh meminta byte
/// secara acak (mis. saat digeser); file dianggap selesai kalau semua
/// bagiannya sudah pernah diterima.
class CacheWriter {
  CacheWriter(this.file, this.length, {this.onComplete});

  final File file;

  /// Ukuran penuh file dalam byte.
  final int length;
  final void Function()? onComplete;

  RandomAccessFile? _out;
  bool _closed = false;

  /// Rentang [awal, akhir) yang sudah ditulis, terurut dan tidak bertumpuk.
  final List<(int, int)> _ranges = [];

  bool get isComplete =>
      _ranges.length == 1 && _ranges.first.$1 == 0 && _ranges.first.$2 >= length;

  void write(int position, List<int> data) {
    if (_closed || data.isEmpty) return;
    try {
      final out = _out ??= file.openSync(mode: FileMode.write);
      out.setPositionSync(position);
      out.writeFromSync(data);
    } on FileSystemException {
      // Memori penuh dsb.: lagu tetap diputar, hanya tidak disimpan.
      discard();
      return;
    }
    _add(position, position + data.length);
    if (isComplete) {
      _close();
      onComplete?.call();
    }
  }

  void _add(int start, int end) {
    final merged = <(int, int)>[];
    for (final (s, e) in _ranges) {
      if (e < start || s > end) {
        merged.add((s, e));
      } else {
        if (s < start) start = s;
        if (e > end) end = e;
      }
    }
    merged.add((start, end));
    merged.sort((a, b) => a.$1.compareTo(b.$1));
    _ranges
      ..clear()
      ..addAll(merged);
  }

  void _close() {
    _closed = true;
    try {
      _out?.closeSync();
    } on FileSystemException {
      // Sudah tertutup.
    }
    _out = null;
  }

  /// Hentikan dan hapus file yang belum lengkap.
  void discard() {
    if (_closed) return;
    final opened = _out != null;
    _close();
    if (!opened) return;
    try {
      file.deleteSync();
    } on FileSystemException {
      // Sudah terhapus.
    }
  }
}
